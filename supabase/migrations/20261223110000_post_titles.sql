-- Community gallery: titles.
--
-- A post can have a title of its own. Until now it had none, because the
-- title of a board can be private and any member can publish. That stays so:
-- the title is what the publisher typed for the post, a copy that belongs to
-- it. The server never takes it from the board, and nothing that happens to
-- the board changes it.
--
-- It is given when publishing, or once afterwards by the publisher when the
-- post has none. After that it cannot be changed. A moderator can take it
-- away with clear_post_title(), and then none can be added again.
--
-- App versions up to 1.3.1 do not send a title, so their posts have none, and
-- they do not know the new keys of post_json() ("title", "can_add_title"),
-- which their parser leaves alone.
--
-- Error codes (SQLSTATE P0001, code as the message):
--
--   not_publisher        only who published it can add a title
--   post_not_published   it is hidden or removed
--   title_already_set    the post has a title
--   title_cleared        a moderator took its title away
--
-- and, as before: invalid_title, not_authenticated, profile_required,
-- post_not_found, not_credited, work_withdrawn, publish_banned.

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

alter table public.posts
  add column title text,
  add column title_cleared_at timestamptz,
  -- As boards_title_length.
  add constraint posts_title_length
    check (title = btrim(title) and char_length(title) between 1 and 40),
  add constraint posts_title_cleared
    check (title is null or title_cleared_at is null);

comment on column public.posts.title is
  'Typed by the publisher for the community, never copied from the board by the server.';
comment on column public.posts.title_cleared_at is
  'A moderator took the title away then: no other can be added. Set with clear_post_title().';

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- A title as it is stored, by the rules of create_board(). Null stays null.
create function public.clean_post_title(p_title text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_title text := btrim(regexp_replace(p_title, '[[:space:]]+', ' ', 'g'));
begin
  if char_length(v_title) not between 1 and 40 then
    raise exception 'invalid_title' using errcode = 'P0001';
  end if;
  return v_title;
end;
$$;

revoke execute on function public.clean_post_title(text) from public, anon, authenticated;

-- As in *_community_avatar_map.sql, plus the title.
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
    -- Like the drawing, it is gone once the post is withdrawn.
    'title', case when p_post.status <> 'withdrawn' then p_post.title end,
    -- Only ever true for the publisher, about themselves: a post does not say
    -- who published it.
    'can_add_title', p_post.publisher_id is not distinct from p_user_id
      and p_user_id is not null
      and p_post.status = 'published'
      and p_post.title is null
      and p_post.title_cleared_at is null,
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
-- Publishing
-- ---------------------------------------------------------------------------

-- As in *_weekly_events.sql, plus the title. Without p_title the post has
-- none. The old function goes away, so that no call is ambiguous.
drop function public.publish_work(uuid, uuid, uuid, boolean, date);

create function public.publish_work(
  p_board_id uuid,
  p_round_id uuid default null,
  p_drawing_id uuid default null,
  p_show_name boolean default false,
  p_event_week date default null,
  p_title text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards;
  v_round public.challenge_rounds;
  v_author_id uuid;
  v_kind text;
  v_status text;
  v_published integer;
  v_oldest timestamptz;
  v_title text;
  v_post_id uuid;
begin
  v_title := public.clean_post_title(p_title);

  -- One publication at a time per user, so parallel requests cannot all pass
  -- the limit below.
  perform 1 from public.profiles p where p.id = v_user_id for no key update;
  perform public.assert_not_publish_banned(v_user_id);

  -- The members cannot change while they are credited. Raises not_a_member
  -- for a board that does not exist, too.
  perform public.lock_board_for_member(p_board_id, v_user_id);
  select b.* into v_board from public.boards b where b.id = p_board_id;

  if v_board.type = 'scrapbook' then
    raise exception 'scrapbook_not_publishable' using errcode = 'P0001';
  elsif v_board.type = 'challenge' then
    select r.* into v_round
    from public.challenge_rounds r
    where r.id = p_round_id and r.board_id = p_board_id;
    if not found or (v_round.mode = 'versus') <> (p_drawing_id is not null) then
      raise exception 'work_not_found' using errcode = 'P0001';
    end if;
    v_kind := v_round.mode;

    if v_kind = 'versus' then
      select d.author_id into v_author_id
      from public.challenge_drawings d
      where d.id = p_drawing_id and d.round_id = p_round_id;
      if not found then
        raise exception 'work_not_found' using errcode = 'P0001';
      end if;
      if v_author_id is distinct from v_user_id then
        raise exception 'not_your_drawing' using errcode = 'P0001';
      end if;
    end if;

    -- The last strokes may still arrive for a moment after the reveal.
    if v_round.started_at is null
       or v_round.phase not in ('reveal', 'done')
       or (
         public.board_is_live(v_board.status, v_board.last_activity_at)
         and now() <= v_round.ends_at + public.challenge_save_grace()
       ) then
      raise exception 'work_not_finished' using errcode = 'P0001';
    end if;
  else
    if p_round_id is not null or p_drawing_id is not null then
      raise exception 'work_not_found' using errcode = 'P0001';
    end if;
    if v_board.status <> 'finished' then
      raise exception 'work_not_finished' using errcode = 'P0001';
    end if;
    v_kind := 'board';
  end if;

  select p.status into v_status
  from public.posts p
  where coalesce(p.drawing_id, p.round_id, p.board_id)
    = coalesce(p_drawing_id, p_round_id, p_board_id);
  if v_status = 'withdrawn' then
    raise exception 'work_withdrawn' using errcode = 'P0001';
  elsif v_status is not null then
    raise exception 'already_published' using errcode = 'P0001';
  end if;

  if not exists (
    select 1
    from public.board_strokes s
    where s.board_id = p_board_id
      and s.round_id is not distinct from p_round_id
      and s.drawing_id is not distinct from p_drawing_id
      and s.tool <> 'eraser'
  ) then
    raise exception 'empty_work' using errcode = 'P0001';
  end if;

  -- Posts that were withdrawn since count too.
  select count(*), min(p.created_at) into v_published, v_oldest
  from public.posts p
  where p.publisher_id = v_user_id
    and p.created_at > now() - public.publish_window();
  if v_published >= public.publish_limit() then
    raise exception 'publish_limit' using
      errcode = 'P0001',
      detail = greatest(
        1,
        ceil(extract(epoch from v_oldest + public.publish_window() - now()))
      )::integer::text;
  end if;

  if p_event_week is not null then
    if p_event_week <> public.event_week_of(now()) then
      raise exception 'event_over' using errcode = 'P0001';
    end if;
    -- From its first post on, the week keeps its theme.
    insert into public.weekly_events (week, text_ar, text_en)
    select e.week, e.text_ar, e.text_en
    from public.event_of_week(p_event_week) as e
    where e.week is not null
    on conflict (week) do nothing;
    if not exists (
      select 1 from public.weekly_events w where w.week = p_event_week
    ) then
      raise exception 'event_not_found' using errcode = 'P0001';
    end if;
  end if;

  insert into public.posts (
    kind, board_id, round_id, drawing_id, publisher_id, event_week, title
  )
  values (
    v_kind, p_board_id, p_round_id, p_drawing_id, v_user_id, p_event_week,
    v_title
  )
  returning id into v_post_id;

  insert into public.post_credits (post_id, user_id, shows_name)
  select v_post_id, part.user_id,
         part.user_id = v_user_id and coalesce(p_show_name, false)
  from (
    -- A versus drawing belongs to its author alone.
    select m.user_id
    from public.board_members m
    where m.board_id = p_board_id and v_kind <> 'versus'
    union
    select s.author_id
    from public.board_strokes s
    where s.board_id = p_board_id
      and s.round_id is not distinct from p_round_id
      and s.drawing_id is not distinct from p_drawing_id
      and s.author_id is not null
  ) as part;

  insert into public.post_notices (post_id, user_id)
  select c.post_id, c.user_id
  from public.post_credits c
  where c.post_id = v_post_id and c.user_id <> v_user_id;

  return v_post_id;
end;
$$;

revoke execute on function public.publish_work(uuid, uuid, uuid, boolean, date, text) from public, anon;
grant execute on function public.publish_work(uuid, uuid, uuid, boolean, date, text) to authenticated;

-- Gives a published post without a title its title, once. Only for who
-- published it. Returns the title as it is stored.
create function public.add_post_title(p_post_id uuid, p_title text)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_title text := public.clean_post_title(p_title);
  v_post public.posts;
begin
  if v_title is null then
    raise exception 'invalid_title' using errcode = 'P0001';
  end if;
  perform public.assert_not_publish_banned(v_user_id);

  v_post := public.lock_credited_post(p_post_id, v_user_id);
  if v_post.publisher_id is distinct from v_user_id then
    raise exception 'not_publisher' using errcode = 'P0001';
  elsif v_post.status = 'withdrawn' then
    raise exception 'work_withdrawn' using errcode = 'P0001';
  elsif v_post.status <> 'published' then
    raise exception 'post_not_published' using errcode = 'P0001';
  elsif v_post.title_cleared_at is not null then
    raise exception 'title_cleared' using errcode = 'P0001';
  elsif v_post.title is not null then
    raise exception 'title_already_set' using errcode = 'P0001';
  end if;

  update public.posts p set title = v_title where p.id = p_post_id;
  return v_title;
end;
$$;

revoke execute on function public.add_post_title(uuid, text) from public, anon;
grant execute on function public.add_post_title(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Moderation
-- ---------------------------------------------------------------------------

-- As in *_community_moderation.sql, with the title at the end: a report can be
-- about it.
create or replace view public.moderation_queue
with (security_invoker = true)
as
select
  p.id as post_id,
  p.status,
  p.kind,
  p.created_at as published_at,
  p.publisher_id,
  (select f.username from public.profiles f where f.id = p.publisher_id)
    as publisher,
  open_reports.total as open_reports,
  open_reports.reasons,
  open_reports.last_at as last_reported_at,
  p.title
from public.posts p
cross join lateral (
  select
    coalesce(sum(by_reason.n), 0)::integer as total,
    coalesce(jsonb_object_agg(by_reason.reason, by_reason.n), '{}'::jsonb)
      as reasons,
    max(by_reason.last_at) as last_at
  from (
    select r.reason, count(*) as n, max(r.created_at) as last_at
    from public.post_reports r
    where r.post_id = p.id and r.reviewed_at is null
    group by r.reason
  ) as by_reason
) as open_reports
where p.status = 'hidden' or open_reports.total > 0
order by (p.status = 'hidden') desc, open_reports.total desc, p.created_at;

revoke all on table public.moderation_queue from public, anon, authenticated;
grant select on table public.moderation_queue to service_role;

-- Takes the title of a post away, for good, and returns it. The drawing, its
-- status and its reports stay as they are. Null when there was no title:
-- nothing changes then.
create function public.clear_post_title(p_post_id uuid)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_title text;
begin
  select p.title into v_title
  from public.posts p
  where p.id = p_post_id
  for update;
  if not found then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;
  if v_title is not null then
    update public.posts p
    set title = null, title_cleared_at = now()
    where p.id = p_post_id;
  end if;
  return v_title;
end;
$$;

revoke execute on function public.clear_post_title(uuid) from public, anon, authenticated;
grant execute on function public.clear_post_title(uuid) to service_role;

notify pgrst, 'reload schema';
