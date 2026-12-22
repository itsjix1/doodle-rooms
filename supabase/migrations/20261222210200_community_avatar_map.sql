-- Community gallery: each avatar once per response.
--
-- A drawn avatar can take 24 KiB, and the credits of a feed repeated it on
-- every post of the same person. A credit that shows a name now only has the
-- key of the avatar:
--
--   { "name": "...", "me": false, "avatar": "<key>" }
--
-- and the avatars themselves are next to the posts:
--
--   { "posts": [...],
--     "avatars": { "<key>": { "avatar_color", "avatar_kind",
--                             "avatar_preset", "avatar_strokes" } } }
--
-- The key is the SHA-256 of that object. It says what the picture is and not
-- whose, so an app can keep a picture for as long as it likes: a changed
-- avatar has another key, and equal ones share theirs. A credit that hides the
-- name has neither a key nor an avatar, and "avatars" has none for it.
--
-- App versions up to 1.3.1 expect the list of posts itself as the answer, and
-- know nothing of avatars. They keep getting that list. The object above is for
-- apps that pass p_avatars, like p_challenges of quick_match().
--
-- This is about get_community_feed(), my_posts() and my_post_notices() (where
-- "posts" is "notices").

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- The avatar of a user as the app reads it.
create or replace function public.avatar_json(p_profile public.profiles)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'avatar_color', p_profile.avatar_color,
    'avatar_kind', p_profile.avatar_kind,
    'avatar_preset', p_profile.avatar_preset,
    'avatar_strokes', p_profile.avatar_strokes
  );
$$;

-- The key of what avatar_json() returned. The text of a jsonb value is always
-- the same for equal values.
create or replace function public.avatar_key(p_avatar jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select encode(sha256(convert_to(p_avatar::text, 'UTF8')), 'hex');
$$;

-- Every avatar the credits of these posts refer to, by key.
create or replace function public.post_avatars_json(p_post_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_object_agg(public.avatar_key(a.avatar), a.avatar), '{}'::jsonb)
  from (
    select distinct public.avatar_json(f) as avatar
    from public.profiles f
    where f.id in (
      select c.user_id
      from public.post_credits c
      where c.post_id = any (p_post_ids) and c.shows_name
    )
  ) as a;
$$;

revoke execute on function public.avatar_json(public.profiles) from public, anon, authenticated;
revoke execute on function public.avatar_key(jsonb) from public, anon, authenticated;
revoke execute on function public.post_avatars_json(uuid[]) from public, anon, authenticated;

-- As in *_avatars.sql, with the key in place of the avatar.
create or replace function public.post_json(
  p_post public.posts,
  p_user_id uuid
)
returns jsonb
language sql
volatile
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p_post.id,
    'kind', p_post.kind,
    'status', p_post.status,
    'created_at', p_post.created_at,
    'reaction_count', p_post.reaction_count,
    'idea', (
      select jsonb_build_object(
        'mood', c.mood, 'text_ar', c.text_ar, 'text_en', c.text_en
      )
      from public.challenge_rounds r
      join public.challenge_candidates c on c.id = r.candidate_id
      where r.id = p_post.round_id and c.own_text is null
    ),
    'credits', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'name', case when c.shows_name then f.display_name end,
          'me', c.user_id is not distinct from p_user_id
        )
        -- Like the name, an avatar can tell who somebody is.
        || case when c.shows_name
          then jsonb_build_object(
            'avatar', public.avatar_key(public.avatar_json(f))
          )
          else '{}'::jsonb
        end
        -- The anonymous ones last and in random order, so that their place
        -- says nothing.
        order by
          c.shows_name desc,
          case when c.shows_name then f.display_name end,
          random()
      )
      from public.post_credits c
      join public.profiles f on f.id = c.user_id
      where c.post_id = p_post.id
    ), '[]'::jsonb),
    'name_shown', (
      select c.shows_name
      from public.post_credits c
      where c.post_id = p_post.id and c.user_id = p_user_id
    ),
    'reactions', public.post_reactions_json(p_post.id),
    'my_reactions', coalesce((
      select jsonb_agg(r.reaction order by r.reaction)
      from public.post_reactions r
      where r.post_id = p_post.id and r.user_id = p_user_id
    ), '[]'::jsonb)
  );
$$;

revoke execute on function public.post_json(public.posts, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The feeds
-- ---------------------------------------------------------------------------
-- A new parameter makes a new function, so the old ones go away. Everything
-- else is as in *_community_reactions_reports.sql.

drop function public.get_community_feed(text, integer, timestamptz, uuid, integer);

create function public.get_community_feed(
  p_feed text default 'newest',
  p_limit integer default 10,
  p_before_created_at timestamptz default null,
  p_before_id uuid default null,
  p_before_reactions integer default null,
  p_avatars boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 10), 1), 30);
  v_posts jsonb;
  v_ids uuid[];
begin
  if p_feed = 'newest' then
    select
      jsonb_agg(
        public.post_json(page.post, v_user_id)
        order by (page.post).created_at desc, (page.post).id desc
      ),
      array_agg((page.post).id)
    into v_posts, v_ids
    from (
      select p as post
      from public.posts p
      where p.status = 'published'
        and (
          p_before_created_at is null
          or (p.created_at, p.id) < (p_before_created_at, p_before_id)
        )
        and not exists (
          select 1 from public.post_hidden_by_user h
          where h.user_id = v_user_id and h.post_id = p.id
        )
      order by p.created_at desc, p.id desc
      limit v_limit
    ) as page;
  elsif p_feed = 'top' then
    select
      jsonb_agg(
        public.post_json(page.post, v_user_id)
        order by (page.post).reaction_count desc,
                 (page.post).created_at desc, (page.post).id desc
      ),
      array_agg((page.post).id)
    into v_posts, v_ids
    from (
      select p as post
      from public.posts p
      where p.status = 'published'
        and p.reaction_count > 0
        and p.created_at > now() - interval '7 days'
        and (
          p_before_created_at is null
          or (p.reaction_count, p.created_at, p.id)
            < (p_before_reactions, p_before_created_at, p_before_id)
        )
        and not exists (
          select 1 from public.post_hidden_by_user h
          where h.user_id = v_user_id and h.post_id = p.id
        )
      order by p.reaction_count desc, p.created_at desc, p.id desc
      limit v_limit
    ) as page;
  else
    raise exception 'invalid_feed' using errcode = 'P0001';
  end if;

  v_posts := coalesce(v_posts, '[]'::jsonb);
  if not coalesce(p_avatars, false) then
    return v_posts;
  end if;
  return jsonb_build_object(
    'posts', v_posts,
    'avatars', public.post_avatars_json(v_ids)
  );
end;
$$;

revoke execute on function public.get_community_feed(text, integer, timestamptz, uuid, integer, boolean) from public;
grant execute on function public.get_community_feed(text, integer, timestamptz, uuid, integer, boolean) to anon, authenticated;

drop function public.my_posts(integer, timestamptz, uuid);

create function public.my_posts(
  p_limit integer default 10,
  p_before_created_at timestamptz default null,
  p_before_id uuid default null,
  p_avatars boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_posts jsonb;
  v_ids uuid[];
begin
  select
    jsonb_agg(
      public.post_json(page.post, v_user_id)
      order by (page.post).created_at desc, (page.post).id desc
    ),
    array_agg((page.post).id)
  into v_posts, v_ids
  from (
    select p as post
    from public.posts p
    join public.post_credits c
      on c.post_id = p.id and c.user_id = v_user_id
    where p.status <> 'withdrawn'
      and (
        p_before_created_at is null
        or (p.created_at, p.id) < (p_before_created_at, p_before_id)
      )
    order by p.created_at desc, p.id desc
    limit least(greatest(coalesce(p_limit, 10), 1), 30)
  ) as page;

  v_posts := coalesce(v_posts, '[]'::jsonb);
  if not coalesce(p_avatars, false) then
    return v_posts;
  end if;
  return jsonb_build_object(
    'posts', v_posts,
    'avatars', public.post_avatars_json(v_ids)
  );
end;
$$;

revoke execute on function public.my_posts(integer, timestamptz, uuid, boolean) from public, anon;
grant execute on function public.my_posts(integer, timestamptz, uuid, boolean) to authenticated;

drop function public.my_post_notices();

-- Returned rows before. The API sends a list of the same objects either way.
create function public.my_post_notices(p_avatars boolean default false)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_notices jsonb;
  v_ids uuid[];
begin
  select
    jsonb_agg(
      jsonb_build_object(
        'id', page.id,
        'seen', page.seen,
        'post', public.post_json(page.post, v_user_id)
      )
      order by page.id desc
    ),
    array_agg((page.post).id)
  into v_notices, v_ids
  from (
    select n.id, n.seen, p as post
    from public.post_notices n
    join public.posts p on p.id = n.post_id
    where n.user_id = v_user_id
    order by n.id desc
    limit 50
  ) as page;

  v_notices := coalesce(v_notices, '[]'::jsonb);
  if not coalesce(p_avatars, false) then
    return v_notices;
  end if;
  return jsonb_build_object(
    'notices', v_notices,
    'avatars', public.post_avatars_json(v_ids)
  );
end;
$$;

revoke execute on function public.my_post_notices(boolean) from public, anon;
grant execute on function public.my_post_notices(boolean) to authenticated;

notify pgrst, 'reload schema';
