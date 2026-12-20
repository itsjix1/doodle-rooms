-- Community gallery: publishing finished drawings.
--
-- A post is a reference to a work, never a picture. Viewers read the strokes
-- of the work through get_post_strokes() and paint them on the device, so a
-- post can only show what was drawn in the app. The kinds of works:
--
--   board    a finished free board
--   team     the drawing of a team round, once the round is over
--   versus   one drawing of a versus round; only its author can publish it
--
-- Scrapbook boards can never be published.
--
-- Consent: any member of the board can publish a board or team work, without
-- waiting for the others. Everybody who has a part in the work is credited:
-- the members of the board, and whoever drew in it and left since. A credit
-- reads "another artist" until that person chooses to show their own name.
-- The others get a notice, and everyone who is credited can withdraw the post
-- at any time. The row of a withdrawn post stays, so that the work can never
-- be published again.
--
-- Free text never reaches the community. The title of the board and own ideas
-- of challenge rounds are not part of a post; ideas from challenge_prompts
-- are. Display names are, for those who chose to show theirs.
--
-- Status of a post:
--
--   published   everybody can see it
--   hidden      reported by several users, waits for a review
--   removed     taken down by a moderator
--   withdrawn   taken back by someone who is credited, for good
--
-- Clients have no access to the tables below, since their rows say who is
-- behind "another artist". They read and write through the functions only.
-- Reactions, hiding, reports and the feeds are in
-- *_community_reactions_reports.sql, moderation is in
-- *_community_moderation.sql.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   scrapbook_not_publishable   scrapbooks stay private
--   work_not_found              no such round or drawing on this board
--   work_not_finished           the board or the round is not finished
--   not_your_drawing            a versus drawing of someone else
--   empty_work                  nothing was drawn
--   already_published           the work is in the community already
--   work_withdrawn              it was withdrawn and stays out
--   publish_limit               6 posts within 24 hours; the error detail is
--                               the seconds to wait
--   publish_banned              publishing and reporting are blocked for this
--                               user; the detail is the seconds that are left,
--                               or nothing when there is no end
--   post_not_found              no such post, or not visible to the caller
--   not_credited                the caller has no part in the work
--
-- and, as before: not_authenticated, profile_required, not_a_member.

-- ---------------------------------------------------------------------------
-- Limits
-- ---------------------------------------------------------------------------

create or replace function public.publish_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 6;
$$;

create or replace function public.publish_window()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '24 hours';
$$;

revoke execute on function public.publish_limit() from public, anon, authenticated;
revoke execute on function public.publish_window() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

-- Not writable for users: their update privilege names other columns only.
alter table public.profiles
  add column publish_banned_until timestamptz;

comment on column public.profiles.publish_banned_until is
  'Until then the user cannot publish or report (infinity: for good). Set with set_publish_ban().';

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  kind text not null,
  board_id uuid not null references public.boards (id) on delete cascade,
  -- Set for rounds.
  round_id uuid references public.challenge_rounds (id) on delete cascade,
  -- Set for versus drawings.
  drawing_id uuid,
  -- Null once the publisher deleted their account; the post is withdrawn then.
  publisher_id uuid references public.profiles (id) on delete set null,
  status text not null default 'published',
  -- Reactions of every kind, kept by a trigger on post_reactions.
  reaction_count integer not null default 0,
  created_at timestamptz not null default now(),
  status_changed_at timestamptz not null default now(),

  constraint posts_drawing_fkey
    foreign key (round_id, drawing_id)
    references public.challenge_drawings (round_id, id)
    on delete cascade,
  constraint posts_kind_check check (
    (kind = 'board' and round_id is null and drawing_id is null)
    or (kind = 'team' and round_id is not null and drawing_id is null)
    or (kind = 'versus' and round_id is not null and drawing_id is not null)
  ),
  constraint posts_status_check
    check (status in ('published', 'hidden', 'removed', 'withdrawn')),
  constraint posts_reaction_count_nonnegative check (reaction_count >= 0)
);

comment on table public.posts is
  'Works published in the community. Internal: read and written through functions only.';

-- One post per work, for good. The ids are random, so those of different
-- kinds never meet.
create unique index posts_work_key
  on public.posts (coalesce(drawing_id, round_id, board_id));
create index posts_newest_idx
  on public.posts (created_at desc, id desc)
  where status = 'published';
create index posts_board_idx on public.posts (board_id);
create index posts_round_idx on public.posts (round_id, drawing_id);
create index posts_publisher_idx on public.posts (publisher_id, created_at);

create table public.post_credits (
  post_id uuid not null references public.posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  -- Only ever changed by that user.
  shows_name boolean not null default false,

  primary key (post_id, user_id)
);

comment on table public.post_credits is
  'Who has a part in a published work. Internal: it names people who are shown as anonymous.';

create index post_credits_user_idx on public.post_credits (user_id);

-- "Your board was published", for everyone who is credited but did not
-- publish it themselves.
create table public.post_notices (
  id bigint generated always as identity primary key,
  post_id uuid not null references public.posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  seen boolean not null default false,
  created_at timestamptz not null default now(),

  constraint post_notices_once_key unique (post_id, user_id)
);

comment on table public.post_notices is
  'Inbox entries about published works. Internal: read and written through functions only.';

create index post_notices_user_idx on public.post_notices (user_id, id desc);

-- No policies: only security definer functions use these tables.
alter table public.posts enable row level security;
alter table public.post_credits enable row level security;
alter table public.post_notices enable row level security;

revoke all on table public.posts from public, anon, authenticated;
revoke all on table public.post_credits from public, anon, authenticated;
revoke all on table public.post_notices from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- Raises publish_banned while the user is banned.
create or replace function public.assert_not_publish_banned(p_user_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_until timestamptz;
begin
  select p.publish_banned_until into v_until
  from public.profiles p
  where p.id = p_user_id;

  if v_until = 'infinity' then
    raise exception 'publish_banned' using errcode = 'P0001';
  elsif v_until > now() then
    raise exception 'publish_banned' using
      errcode = 'P0001',
      detail = greatest(1, ceil(extract(epoch from v_until - now())))::bigint::text;
  end if;
end;
$$;

revoke execute on function public.assert_not_publish_banned(uuid) from public, anon, authenticated;

-- Locks a post that p_user_id is credited on and returns it.
create or replace function public.lock_credited_post(
  p_post_id uuid,
  p_user_id uuid
)
returns public.posts
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_post public.posts;
begin
  select p.* into v_post from public.posts p where p.id = p_post_id for update;
  if not found then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.post_credits c
    where c.post_id = p_post_id and c.user_id = p_user_id
  ) then
    raise exception 'not_credited' using errcode = 'P0001';
  end if;
  return v_post;
end;
$$;

revoke execute on function public.lock_credited_post(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Publishing
-- ---------------------------------------------------------------------------

-- Publishes a work and returns the id of the post. Pass the board alone for a
-- free board, with p_round_id for a round, and with p_drawing_id too for a
-- versus drawing. p_show_name is the caller's choice about their own name.
create or replace function public.publish_work(
  p_board_id uuid,
  p_round_id uuid default null,
  p_drawing_id uuid default null,
  p_show_name boolean default false
)
returns uuid
language plpgsql
volatile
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
  v_post_id uuid;
begin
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

  insert into public.posts (kind, board_id, round_id, drawing_id, publisher_id)
  values (v_kind, p_board_id, p_round_id, p_drawing_id, v_user_id)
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

revoke execute on function public.publish_work(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.publish_work(uuid, uuid, uuid, boolean) to authenticated;

-- Takes a post out of the community, for good. Everyone who is credited can
-- do it. Withdrawing again changes nothing.
create or replace function public.withdraw_post(p_post_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  perform public.lock_credited_post(p_post_id, v_user_id);

  update public.posts p
  set status = 'withdrawn', status_changed_at = now()
  where p.id = p_post_id and p.status <> 'withdrawn';
end;
$$;

revoke execute on function public.withdraw_post(uuid) from public, anon;
grant execute on function public.withdraw_post(uuid) to authenticated;

-- Shows the caller's own display name on a post, or "another artist" again.
create or replace function public.set_post_name_shown(
  p_post_id uuid,
  p_shown boolean
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_post public.posts := public.lock_credited_post(p_post_id, v_user_id);
begin
  if v_post.status = 'withdrawn' then
    raise exception 'work_withdrawn' using errcode = 'P0001';
  end if;

  update public.post_credits c
  set shows_name = coalesce(p_shown, false)
  where c.post_id = p_post_id and c.user_id = v_user_id;
end;
$$;

revoke execute on function public.set_post_name_shown(uuid, boolean) from public, anon;
grant execute on function public.set_post_name_shown(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading: the strokes of a post
-- ---------------------------------------------------------------------------

-- One page of the strokes of a post in painting order, paged like
-- get_board_strokes(). Open to guests. Returns the strokes of that work only,
-- and not who drew them. Posts that are hidden or removed can only be read by
-- those who are credited, withdrawn ones by nobody.
create or replace function public.get_post_strokes(
  p_post_id uuid,
  p_after_seq bigint default 0,
  p_limit integer default 1000
)
returns table (
  id uuid,
  seq bigint,
  tool text,
  color text,
  width real,
  points jsonb
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 1000), 1), 1000);
  v_post public.posts;
begin
  select p.* into v_post
  from public.posts p
  where p.id = p_post_id
    and (
      p.status = 'published'
      or (
        p.status in ('hidden', 'removed')
        and exists (
          select 1 from public.post_credits c
          where c.post_id = p.id and c.user_id = v_user_id
        )
      )
    );
  if not found then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;

  if v_post.round_id is null then
    return query
    select s.id, s.seq, s.tool, s.color, s.width, s.points
    from public.board_strokes s
    where s.board_id = v_post.board_id
      and s.round_id is null
      and s.seq > coalesce(p_after_seq, 0)
    order by s.seq
    limit v_limit;
  else
    return query
    select s.id, s.seq, s.tool, s.color, s.width, s.points
    from public.board_strokes s
    where s.round_id = v_post.round_id
      and s.drawing_id is not distinct from v_post.drawing_id
      and s.seq > coalesce(p_after_seq, 0)
    order by s.seq
    limit v_limit;
  end if;
end;
$$;

revoke execute on function public.get_post_strokes(uuid, bigint, integer) from public;
grant execute on function public.get_post_strokes(uuid, bigint, integer) to anon, authenticated;

notify pgrst, 'reload schema';
