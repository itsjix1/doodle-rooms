-- Community gallery: reactions, hiding posts, reports, and the feeds.
--
--   reactions   love, creative, funny and cute. Each user can give each of
--               them once per post.
--   hiding      a user can hide a post for themselves.
--   reports     one per user and post, at most 20 within 24 hours. A post
--               that 3 different users reported is hidden for everyone until
--               it is reviewed (*_community_moderation.sql). Reports stay when
--               the reporter deletes their account, without saying who it was.
--
-- Guests can read the feeds. Everything else needs an account.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   invalid_reaction        no such reaction
--   invalid_report_reason   no such reason
--   invalid_feed            no such feed
--   own_post                the caller is credited on the post; they can
--                           withdraw it
--   already_reported        the caller reported this post before
--   report_limit            20 reports within 24 hours; the error detail is
--                           the seconds to wait
--
-- and those of *_community_posts.sql.

create or replace function public.report_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 20;
$$;

create or replace function public.report_window()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '24 hours';
$$;

-- Reports by different users after which a post is hidden.
create or replace function public.auto_hide_reports()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 3;
$$;

revoke execute on function public.report_limit() from public, anon, authenticated;
revoke execute on function public.report_window() from public, anon, authenticated;
revoke execute on function public.auto_hide_reports() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.post_reactions (
  post_id uuid not null references public.posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  reaction text not null,
  created_at timestamptz not null default now(),

  primary key (post_id, user_id, reaction),
  constraint post_reactions_reaction_check
    check (reaction in ('love', 'creative', 'funny', 'cute'))
);

comment on table public.post_reactions is
  'Reactions to posts. Internal: read and written through functions only.';

create index post_reactions_user_idx on public.post_reactions (user_id);

create table public.post_hidden_by_user (
  post_id uuid not null references public.posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),

  primary key (user_id, post_id)
);

comment on table public.post_hidden_by_user is
  'Posts a user does not want to see. Internal: written through functions only.';

create index post_hidden_by_user_post_idx on public.post_hidden_by_user (post_id);

create table public.post_reports (
  id bigint generated always as identity primary key,
  post_id uuid not null references public.posts (id) on delete cascade,
  -- Null once the reporter deleted their account.
  reporter_id uuid references public.profiles (id) on delete set null,
  reason text not null,
  created_at timestamptz not null default now(),
  -- When a moderator decided about it.
  reviewed_at timestamptz,

  constraint post_reports_once_key unique (post_id, reporter_id),
  constraint post_reports_reason_check check (
    reason in ('inappropriate', 'hateful', 'personal_info', 'spam', 'other')
  )
);

comment on table public.post_reports is
  'Reports of posts, kept for moderation. Internal: written through report_post() only.';

create index post_reports_reporter_idx
  on public.post_reports (reporter_id, created_at);
create index post_reports_open_idx
  on public.post_reports (post_id)
  where reviewed_at is null;

-- No policies: only security definer functions use these tables.
alter table public.post_reactions enable row level security;
alter table public.post_hidden_by_user enable row level security;
alter table public.post_reports enable row level security;

revoke all on table public.post_reactions from public, anon, authenticated;
revoke all on table public.post_hidden_by_user from public, anon, authenticated;
revoke all on table public.post_reports from public, anon, authenticated;

-- The week's top posts are ordered by posts.reaction_count. A trigger keeps
-- it, so it is right too when reactions go away with an account.
create or replace function public.handle_post_reaction_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    update public.posts p
    set reaction_count = p.reaction_count + 1
    where p.id = new.post_id;
  else
    update public.posts p
    set reaction_count = p.reaction_count - 1
    where p.id = old.post_id;
  end if;
  return null;
end;
$$;

revoke execute on function public.handle_post_reaction_changed() from public, anon, authenticated;

create trigger post_reactions_count
  after insert or delete on public.post_reactions
  for each row
  execute function public.handle_post_reaction_changed();

-- ---------------------------------------------------------------------------
-- Reactions
-- ---------------------------------------------------------------------------

create or replace function public.post_reactions_json(p_post_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'love', count(*) filter (where r.reaction = 'love'),
    'creative', count(*) filter (where r.reaction = 'creative'),
    'funny', count(*) filter (where r.reaction = 'funny'),
    'cute', count(*) filter (where r.reaction = 'cute')
  )
  from public.post_reactions r
  where r.post_id = p_post_id;
$$;

revoke execute on function public.post_reactions_json(uuid) from public, anon, authenticated;

-- Gives a reaction (p_on) or takes it back, and returns the counts. Asking
-- for what is already so changes nothing, so a retry is safe.
create or replace function public.set_post_reaction(
  p_post_id uuid,
  p_reaction text,
  p_on boolean
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_reaction is null
     or p_reaction not in ('love', 'creative', 'funny', 'cute') then
    raise exception 'invalid_reaction' using errcode = 'P0001';
  end if;

  perform 1 from public.posts p
  where p.id = p_post_id and p.status = 'published'
  for update;
  if not found then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;

  if coalesce(p_on, false) then
    insert into public.post_reactions (post_id, user_id, reaction)
    values (p_post_id, v_user_id, p_reaction)
    on conflict on constraint post_reactions_pkey do nothing;
  else
    delete from public.post_reactions r
    where r.post_id = p_post_id
      and r.user_id = v_user_id
      and r.reaction = p_reaction;
  end if;

  return public.post_reactions_json(p_post_id);
end;
$$;

revoke execute on function public.set_post_reaction(uuid, text, boolean) from public, anon;
grant execute on function public.set_post_reaction(uuid, text, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Hiding a post for oneself
-- ---------------------------------------------------------------------------

create or replace function public.set_post_hidden(
  p_post_id uuid,
  p_hidden boolean
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if not coalesce(p_hidden, false) then
    delete from public.post_hidden_by_user h
    where h.post_id = p_post_id and h.user_id = v_user_id;
    return;
  end if;

  if not exists (
    select 1 from public.posts p
    where p.id = p_post_id and p.status = 'published'
  ) then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;
  insert into public.post_hidden_by_user (post_id, user_id)
  values (p_post_id, v_user_id)
  on conflict on constraint post_hidden_by_user_pkey do nothing;
end;
$$;

revoke execute on function public.set_post_hidden(uuid, boolean) from public, anon;
grant execute on function public.set_post_hidden(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Reports
-- ---------------------------------------------------------------------------

-- Reports a post, and hides it for the reporter.
create or replace function public.report_post(p_post_id uuid, p_reason text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_count integer;
  v_oldest timestamptz;
begin
  if p_reason is null or p_reason not in (
    'inappropriate', 'hateful', 'personal_info', 'spam', 'other'
  ) then
    raise exception 'invalid_report_reason' using errcode = 'P0001';
  end if;

  -- One report at a time per user, so parallel requests cannot all pass the
  -- limit below.
  perform 1 from public.profiles p where p.id = v_user_id for no key update;
  perform public.assert_not_publish_banned(v_user_id);

  -- And one at a time per post, so the third one sees the other two.
  perform 1 from public.posts p
  where p.id = p_post_id and p.status = 'published'
  for update;
  if not found then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.post_credits c
    where c.post_id = p_post_id and c.user_id = v_user_id
  ) then
    raise exception 'own_post' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.post_reports r
    where r.post_id = p_post_id and r.reporter_id = v_user_id
  ) then
    raise exception 'already_reported' using errcode = 'P0001';
  end if;

  select count(*), min(r.created_at) into v_count, v_oldest
  from public.post_reports r
  where r.reporter_id = v_user_id
    and r.created_at > now() - public.report_window();
  if v_count >= public.report_limit() then
    raise exception 'report_limit' using
      errcode = 'P0001',
      detail = greatest(
        1,
        ceil(extract(epoch from v_oldest + public.report_window() - now()))
      )::integer::text;
  end if;

  insert into public.post_reports (post_id, reporter_id, reason)
  values (p_post_id, v_user_id, p_reason);
  insert into public.post_hidden_by_user (post_id, user_id)
  values (p_post_id, v_user_id)
  on conflict on constraint post_hidden_by_user_pkey do nothing;

  -- Each row is another user. Reports a moderator decided about do not count:
  -- a restored post is only hidden again by new ones.
  if (
    select count(*) from public.post_reports r
    where r.post_id = p_post_id and r.reviewed_at is null
  ) >= public.auto_hide_reports() then
    update public.posts p
    set status = 'hidden', status_changed_at = now()
    where p.id = p_post_id;
  end if;
end;
$$;

revoke execute on function public.report_post(uuid, text) from public, anon;
grant execute on function public.report_post(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading: feeds, own posts and the inbox
-- ---------------------------------------------------------------------------

-- A post as the app reads it. Says nothing about who is behind an anonymous
-- credit, or who published it.
--
--   idea           the prompt that was drawn; null for free boards and for
--                  own ideas, which are free text
--   credits        name: null for "another artist"; me: that is the caller
--   name_shown     the caller's own choice; null when they have no part in it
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

-- One page of a feed, as an array of posts (see post_json). Open to guests.
--
--   newest   every post, newest first
--   top      posts of the last 7 days that got reactions, most first
--
-- For the next page pass created_at and id of the last post, and for 'top'
-- its reaction_count too. A page shorter than the limit is the last one.
create or replace function public.get_community_feed(
  p_feed text default 'newest',
  p_limit integer default 10,
  p_before_created_at timestamptz default null,
  p_before_id uuid default null,
  p_before_reactions integer default null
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
  v_result jsonb;
begin
  if p_feed = 'newest' then
    select jsonb_agg(
      public.post_json(page.post, v_user_id)
      order by (page.post).created_at desc, (page.post).id desc
    ) into v_result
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
    select jsonb_agg(
      public.post_json(page.post, v_user_id)
      order by (page.post).reaction_count desc,
               (page.post).created_at desc, (page.post).id desc
    ) into v_result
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

  return coalesce(v_result, '[]'::jsonb);
end;
$$;

revoke execute on function public.get_community_feed(text, integer, timestamptz, uuid, integer) from public;
grant execute on function public.get_community_feed(text, integer, timestamptz, uuid, integer) to anon, authenticated;

-- The posts the caller is credited on, newest first, so that they can always
-- withdraw them. Paged like the newest feed. Withdrawn ones are left out.
create or replace function public.my_posts(
  p_limit integer default 10,
  p_before_created_at timestamptz default null,
  p_before_id uuid default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  return coalesce((
    select jsonb_agg(
      public.post_json(page.post, v_user_id)
      order by (page.post).created_at desc, (page.post).id desc
    )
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
    ) as page
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.my_posts(integer, timestamptz, uuid) from public, anon;
grant execute on function public.my_posts(integer, timestamptz, uuid) to authenticated;

-- What of a board was published, withdrawn posts included, for its members.
-- Someone else's versus drawing is left out: whether they published it is
-- their business. name_shown is null for members who are not credited, since
-- they joined later.
create or replace function public.get_board_posts(p_board_id uuid)
returns table (
  id uuid,
  round_id uuid,
  drawing_id uuid,
  status text,
  name_shown boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
begin
  if not exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;

  return query
  select p.id, p.round_id, p.drawing_id, p.status, c.shows_name
  from public.posts p
  left join public.post_credits c
    on c.post_id = p.id and c.user_id = v_user_id
  where p.board_id = p_board_id
    and (p.kind <> 'versus' or c.user_id is not null);
end;
$$;

revoke execute on function public.get_board_posts(uuid) from public, anon;
grant execute on function public.get_board_posts(uuid) to authenticated;

-- The caller's newest notices (at most 50) with their posts, newest first.
create or replace function public.my_post_notices()
returns table (id bigint, seen boolean, post jsonb)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
begin
  return query
  select n.id, n.seen, public.post_json(p, v_user_id)
  from public.post_notices n
  join public.posts p on p.id = n.post_id
  where n.user_id = v_user_id
  order by n.id desc
  limit 50;
end;
$$;

revoke execute on function public.my_post_notices() from public, anon;
grant execute on function public.my_post_notices() to authenticated;

-- Marks the caller's notices up to p_last_id as seen. One that arrived after
-- the app read its list stays new.
create or replace function public.mark_post_notices_seen(p_last_id bigint)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  update public.post_notices n
  set seen = true
  where n.user_id = v_user_id and n.id <= p_last_id and not n.seen;
end;
$$;

revoke execute on function public.mark_post_notices_seen(bigint) from public, anon;
grant execute on function public.mark_post_notices_seen(bigint) to authenticated;

notify pgrst, 'reload schema';
