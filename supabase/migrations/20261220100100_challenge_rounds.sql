-- Challenge boards: rounds, ideas, votes and the clock.
--
-- A challenge board plays rounds, one at a time, at most 20:
--
--   picking ──▶ drawing ──▶ reveal ──▶ done
--
--   picking   Members collect up to 4 ideas and vote for one. Starts with one
--             random idea from challenge_prompts. Ends when every member is
--             ready, or when an admin starts it (at least 2 members).
--   drawing   From started_at to ends_at. The winning idea has the most votes;
--             with a tie, the one that was added first.
--   reveal    From the first reveal_challenge_round() after ends_at. Nothing
--             is scheduled on the server: any member's app makes that call.
--   done      The next round was started, or the board finished or expired.
--
-- Modes: in 'team' everyone draws on one canvas, in 'versus' everyone draws
-- alone. Strokes, and who may see them when, are in *_challenge_strokes.sql.
-- Badges are in *_challenge_badges.sql.
--
-- Clients read with get_challenge_state() and get_challenge_history(), and
-- write through the functions below only. Each of them locks the board, so
-- changes to a board happen one after the other, and returns the state after
-- the change. Every change raises the round's revision, so a client can tell
-- which of two states is newer.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   invalid_round_mode        mode is not team or versus
--   invalid_round_minutes     minutes are not 5, 10 or 15
--   invalid_mood              no such mood
--   invalid_idea              an own idea is empty, over 60 characters or has
--                             control characters
--   not_a_challenge           the board has another type
--   round_not_picking         the round has already started
--   round_not_drawing         the round has not started yet
--   round_not_over            its time is not over, or the current round must
--                             end before the next one starts
--   round_limit               the board already played 20 rounds
--   candidate_limit           the round already has 4 ideas
--   candidate_not_found       no such idea in this round
--   no_candidates             there is nothing to draw yet
--   no_prompt_available       no unused idea left for this mood
--   own_ideas_private_only    own ideas are for private boards
--   not_enough_members        a round needs at least 2 members
--   extension_not_available   not a team round, already extended, or not in
--                             its last 2 minutes
--
-- and, as before: not_authenticated, profile_required, not_a_member,
-- not_admin, board_closed.

-- ---------------------------------------------------------------------------
-- Limits
-- ---------------------------------------------------------------------------

create or replace function public.challenge_round_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 20;
$$;

create or replace function public.challenge_candidate_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 4;
$$;

revoke execute on function public.challenge_round_limit() from public, anon, authenticated;
revoke execute on function public.challenge_candidate_limit() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.challenge_rounds (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.boards (id) on delete cascade,
  number integer not null,
  mode text not null,
  minutes integer not null,
  phase text not null default 'picking',
  -- The idea that is drawn; set when drawing starts.
  candidate_id uuid,
  started_at timestamptz,
  ends_at timestamptz,
  extended boolean not null default false,
  -- Raised with every change of the round or anything that belongs to it.
  revision integer not null default 1,
  created_at timestamptz not null default now(),

  constraint challenge_rounds_number_key unique (board_id, number),
  constraint challenge_rounds_number_range check (number between 1 and 20),
  constraint challenge_rounds_mode_check check (mode in ('team', 'versus')),
  constraint challenge_rounds_minutes_check check (minutes in (5, 10, 15)),
  constraint challenge_rounds_phase_check
    check (phase in ('picking', 'drawing', 'reveal', 'done')),
  -- A round that never started can still be done: its board was closed.
  constraint challenge_rounds_started_check check (
    (started_at is null) = (ends_at is null)
    and (started_at is null) = (candidate_id is null)
    and (phase <> 'picking' or started_at is null)
    and (phase not in ('drawing', 'reveal') or started_at is not null)
  )
);

comment on table public.challenge_rounds is
  'Rounds of challenge boards. Read by members, written through the challenge functions only.';

create table public.challenge_candidates (
  -- Generated by the client, so a retry does not add an idea twice.
  id uuid primary key,
  round_id uuid not null references public.challenge_rounds (id) on delete cascade,
  board_id uuid not null references public.boards (id) on delete cascade,
  -- The order in which ideas were added.
  seq bigint generated always as identity,
  -- The prompt it is a copy of; null for an own idea.
  prompt_id bigint references public.challenge_prompts (id) on delete set null,
  -- Who added it. Null for the card a round starts with, and once that
  -- member deleted their account.
  author_id uuid references public.profiles (id) on delete set null,
  mood text,
  text_ar text,
  text_en text,
  own_text text,
  created_at timestamptz not null default now(),

  constraint challenge_candidates_round_key unique (round_id, id),
  -- Either a copy of a prompt or an own idea.
  constraint challenge_candidates_text_check check (
    (own_text is null
      and mood is not null and text_ar is not null and text_en is not null)
    or (own_text is not null
      and prompt_id is null and mood is null
      and text_ar is null and text_en is null)
  ),
  constraint challenge_candidates_own_text_check
    check (char_length(own_text) between 1 and 60)
);

comment on table public.challenge_candidates is
  'Ideas members can vote for in a round. Read by members, written through the challenge functions only.';

create index challenge_candidates_board_idx
  on public.challenge_candidates (board_id);
create index challenge_candidates_author_idx
  on public.challenge_candidates (author_id);
create index challenge_candidates_prompt_idx
  on public.challenge_candidates (prompt_id);

-- Deferred, since both rows go away together with their board.
alter table public.challenge_rounds
  add constraint challenge_rounds_candidate_fkey
    foreign key (id, candidate_id)
    references public.challenge_candidates (round_id, id)
    deferrable initially deferred;

-- What each member decided in a round: their vote, whether they are ready,
-- and whether they want more time. Goes away with the membership.
create table public.challenge_ballots (
  round_id uuid not null references public.challenge_rounds (id) on delete cascade,
  board_id uuid not null,
  user_id uuid not null,
  candidate_id uuid,
  ready boolean not null default false,
  wants_extension boolean not null default false,

  primary key (round_id, user_id),
  constraint challenge_ballots_member_fkey
    foreign key (board_id, user_id)
    references public.board_members (board_id, user_id)
    on delete cascade,
  constraint challenge_ballots_candidate_fkey
    foreign key (round_id, candidate_id)
    references public.challenge_candidates (round_id, id)
    on delete cascade
);

comment on table public.challenge_ballots is
  'Votes, ready marks and extension votes of a round. Read by members, written through the challenge functions only.';

create index challenge_ballots_member_idx
  on public.challenge_ballots (board_id, user_id);
create index challenge_ballots_candidate_idx
  on public.challenge_ballots (round_id, candidate_id);

-- ---------------------------------------------------------------------------
-- Row level security and privileges
-- ---------------------------------------------------------------------------

alter table public.challenge_rounds enable row level security;
alter table public.challenge_candidates enable row level security;
alter table public.challenge_ballots enable row level security;

revoke all on table public.challenge_rounds from anon, authenticated;
revoke all on table public.challenge_candidates from anon, authenticated;
revoke all on table public.challenge_ballots from anon, authenticated;

grant select on table public.challenge_rounds to authenticated;
grant select on table public.challenge_candidates to authenticated;
grant select on table public.challenge_ballots to authenticated;

create policy "Members can view the rounds of their boards"
  on public.challenge_rounds
  for select
  to authenticated
  using (public.is_board_member(board_id));

create policy "Members can view the ideas of their boards"
  on public.challenge_candidates
  for select
  to authenticated
  using (public.is_board_member(board_id));

create policy "Members can view the round votes of their boards"
  on public.challenge_ballots
  for select
  to authenticated
  using (public.is_board_member(board_id));

-- No insert, update or delete policies: every change goes through the
-- functions below.

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- One round with its ideas and votes, as the app reads it.
-- *_challenge_badges.sql adds the drawings.
create or replace function public.challenge_round_json(p_round_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', r.id,
    'number', r.number,
    'mode', r.mode,
    'minutes', r.minutes,
    'phase', r.phase,
    'candidate_id', r.candidate_id,
    'started_at', r.started_at,
    'ends_at', r.ends_at,
    'extended', r.extended,
    'revision', r.revision,
    'candidates', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', c.id,
          'author_id', c.author_id,
          'mood', c.mood,
          'text_ar', c.text_ar,
          'text_en', c.text_en,
          'own_text', c.own_text,
          'votes', coalesce((
            select jsonb_agg(b.user_id order by b.user_id)
            from public.challenge_ballots b
            where b.round_id = r.id and b.candidate_id = c.id
          ), '[]'::jsonb)
        )
        order by c.seq
      )
      from public.challenge_candidates c
      where c.round_id = r.id
    ), '[]'::jsonb),
    'ready', coalesce((
      select jsonb_agg(b.user_id order by b.user_id)
      from public.challenge_ballots b
      where b.round_id = r.id and b.ready
    ), '[]'::jsonb),
    'extension_votes', coalesce((
      select jsonb_agg(b.user_id order by b.user_id)
      from public.challenge_ballots b
      where b.round_id = r.id and b.wants_extension
    ), '[]'::jsonb)
  )
  from public.challenge_rounds r
  where r.id = p_round_id;
$$;

revoke execute on function public.challenge_round_json(uuid) from public, anon, authenticated;

-- The server's time and the current (latest) round. The time is read when the
-- answer is made: the app sets its countdown by it.
create or replace function public.challenge_state_json(p_board_id uuid)
returns jsonb
language sql
volatile
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'server_now', clock_timestamp(),
    'round', (
      select public.challenge_round_json(r.id)
      from public.challenge_rounds r
      where r.board_id = p_board_id
      order by r.number desc
      limit 1
    )
  );
$$;

revoke execute on function public.challenge_state_json(uuid) from public, anon, authenticated;

-- What someone who joins late, or missed messages, needs to catch up.
create or replace function public.get_challenge_state(p_board_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if not exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  return public.challenge_state_json(p_board_id);
end;
$$;

revoke execute on function public.get_challenge_state(uuid) from public, anon;
grant execute on function public.get_challenge_state(uuid) to authenticated;

-- Every round that was drawn, first one first. Also for closed boards.
create or replace function public.get_challenge_history(p_board_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if not exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  return coalesce((
    select jsonb_agg(public.challenge_round_json(r.id) order by r.number)
    from public.challenge_rounds r
    where r.board_id = p_board_id
      and r.started_at is not null
      and r.phase in ('reveal', 'done')
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.get_challenge_history(uuid) from public, anon;
grant execute on function public.get_challenge_history(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- Locks the board of a round and returns the round as it is under the lock.
-- Checks that the caller is a member (an admin, with p_admin) and that the
-- board is live. A round that does not exist reads like someone else's.
create or replace function public.lock_challenge_round(
  p_round_id uuid,
  p_user_id uuid,
  p_admin boolean default false
)
returns public.challenge_rounds
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_board public.boards;
  v_role text;
  v_round public.challenge_rounds;
begin
  -- No key update: inserting rows that reference the board only needs a key
  -- share lock on it.
  select b.* into v_board
  from public.boards b
  where b.id = (
    select r.board_id from public.challenge_rounds r where r.id = p_round_id
  )
  for no key update;

  select m.role into v_role
  from public.board_members m
  where m.board_id = v_board.id and m.user_id = p_user_id;
  if v_role is null then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;
  if p_admin and v_role <> 'admin' then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;

  select r.* into v_round from public.challenge_rounds r where r.id = p_round_id;
  return v_round;
end;
$$;

-- Counts a change of a round: its revision, and activity on the board.
create or replace function public.touch_challenge_round(p_round_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_board_id uuid;
begin
  update public.challenge_rounds r
  set revision = r.revision + 1
  where r.id = p_round_id
  returning r.board_id into v_board_id;

  update public.boards b set last_activity_at = now() where b.id = v_board_id;
end;
$$;

-- Adds a random prompt to a round. Prompts that are already in the round are
-- out, and those this board has seen before only come when nothing else is
-- left. Returns false when there is none.
create or replace function public.add_challenge_prompt(
  p_round public.challenge_rounds,
  p_candidate_id uuid,
  p_author_id uuid,
  p_mood text
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  insert into public.challenge_candidates (
    id, round_id, board_id, prompt_id, author_id, mood, text_ar, text_en
  )
  select p_candidate_id, p_round.id, p_round.board_id, p.id, p_author_id,
         p.mood, p.text_ar, p.text_en
  from public.challenge_prompts p
  where p.active
    and (p_mood is null or p.mood = p_mood)
    and not exists (
      select 1 from public.challenge_candidates c
      where c.round_id = p_round.id and c.prompt_id = p.id
    )
  order by
    exists (
      select 1 from public.challenge_candidates c
      where c.board_id = p_round.board_id and c.prompt_id = p.id
    ),
    random()
  limit 1;
  return found;
end;
$$;

-- Opens a round with its first idea.
create or replace function public.open_challenge_round(
  p_board_id uuid,
  p_number integer,
  p_mode text,
  p_minutes integer
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_round public.challenge_rounds;
begin
  if p_mode is null or p_mode not in ('team', 'versus') then
    raise exception 'invalid_round_mode' using errcode = 'P0001';
  end if;
  if p_minutes is null or p_minutes not in (5, 10, 15) then
    raise exception 'invalid_round_minutes' using errcode = 'P0001';
  end if;

  insert into public.challenge_rounds (board_id, number, mode, minutes)
  values (p_board_id, p_number, p_mode, p_minutes)
  returning * into v_round;

  -- If every prompt was retired, the round opens without an idea and waits
  -- for an own one.
  perform public.add_challenge_prompt(v_round, gen_random_uuid(), null, null);
end;
$$;

-- Starts the clock with the winning idea: most votes, then first added.
create or replace function public.begin_challenge_drawing(p_round_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_candidate_id uuid;
begin
  select c.id into v_candidate_id
  from public.challenge_candidates c
  left join public.challenge_ballots b
    on b.round_id = c.round_id and b.candidate_id = c.id
  where c.round_id = p_round_id
  group by c.id, c.seq
  order by count(b.user_id) desc, c.seq
  limit 1;

  update public.challenge_rounds r
  set phase = 'drawing',
      candidate_id = v_candidate_id,
      started_at = now(),
      ends_at = now() + make_interval(mins => r.minutes)
  where r.id = p_round_id;
end;
$$;

-- Does what the ballots of a round ask for: starts it when every member is
-- ready, extends it when a majority wants more time. Called under the lock on
-- the board, after a ballot or the members changed.
create or replace function public.count_challenge_ballots(p_round_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_round public.challenge_rounds;
  v_members integer;
  v_ready integer;
  v_extension integer;
begin
  select r.* into v_round from public.challenge_rounds r where r.id = p_round_id;

  select count(*)::integer into v_members
  from public.board_members m
  where m.board_id = v_round.board_id;

  select count(*) filter (where b.ready)::integer,
         count(*) filter (where b.wants_extension)::integer
  into v_ready, v_extension
  from public.challenge_ballots b
  where b.round_id = p_round_id;

  if v_round.phase = 'picking' then
    if v_members >= 2 and v_ready >= v_members and exists (
      select 1 from public.challenge_candidates c where c.round_id = p_round_id
    ) then
      perform public.begin_challenge_drawing(p_round_id);
    end if;
  elsif v_round.phase = 'drawing'
    and v_round.mode = 'team'
    and not v_round.extended
    and now() < v_round.ends_at
    and v_extension * 2 > v_members
  then
    update public.challenge_rounds r
    set ends_at = r.ends_at + interval '5 minutes', extended = true
    where r.id = p_round_id;
  end if;
end;
$$;

revoke execute on function public.lock_challenge_round(uuid, uuid, boolean) from public, anon, authenticated;
revoke execute on function public.touch_challenge_round(uuid) from public, anon, authenticated;
revoke execute on function public.add_challenge_prompt(public.challenge_rounds, uuid, uuid, text) from public, anon, authenticated;
revoke execute on function public.open_challenge_round(uuid, integer, text, integer) from public, anon, authenticated;
revoke execute on function public.begin_challenge_drawing(uuid) from public, anon, authenticated;
revoke execute on function public.count_challenge_ballots(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Picking
-- ---------------------------------------------------------------------------

-- Adds an idea: a random card (of one mood, with p_mood) or, on private
-- boards, the caller's own words (p_own_text). p_candidate_id is made by the
-- client; sending it again changes nothing.
create or replace function public.add_challenge_candidate(
  p_round_id uuid,
  p_candidate_id uuid,
  p_mood text default null,
  p_own_text text default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id);
  v_text text := btrim(p_own_text, E' \t\r\n');
begin
  if exists (
    select 1 from public.challenge_candidates c
    where c.id = p_candidate_id
      and c.round_id = p_round_id
      and c.author_id = v_user_id
  ) then
    return public.challenge_state_json(v_round.board_id);
  end if;
  if v_round.phase <> 'picking' then
    raise exception 'round_not_picking' using errcode = 'P0001';
  end if;

  if p_own_text is not null then
    if (
      select b.visibility from public.boards b where b.id = v_round.board_id
    ) <> 'private' then
      raise exception 'own_ideas_private_only' using errcode = 'P0001';
    end if;
    -- The rules of scrapbook notes, with a shorter limit.
    if char_length(v_text) not between 1 and 60
       or v_text !~ '[^[:space:]]'
       or replace(v_text, E'\n', '') ~ '[[:cntrl:]]' then
      raise exception 'invalid_idea' using errcode = 'P0001';
    end if;
  elsif p_mood is not null
    and p_mood not in ('eerie', 'cozy', 'nostalgic', 'twist') then
    raise exception 'invalid_mood' using errcode = 'P0001';
  end if;

  if (
    select count(*) from public.challenge_candidates c where c.round_id = p_round_id
  ) >= public.challenge_candidate_limit() then
    raise exception 'candidate_limit' using errcode = 'P0001';
  end if;

  if p_own_text is not null then
    insert into public.challenge_candidates (id, round_id, board_id, author_id, own_text)
    values (p_candidate_id, p_round_id, v_round.board_id, v_user_id, v_text);
  elsif not public.add_challenge_prompt(v_round, p_candidate_id, v_user_id, p_mood) then
    raise exception 'no_prompt_available' using errcode = 'P0001';
  end if;

  perform public.touch_challenge_round(p_round_id);
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.add_challenge_candidate(uuid, uuid, text, text) from public, anon;
grant execute on function public.add_challenge_candidate(uuid, uuid, text, text) to authenticated;

-- The caller's vote. Voting again moves it.
create or replace function public.vote_challenge_candidate(
  p_round_id uuid,
  p_candidate_id uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id);
begin
  if v_round.phase <> 'picking' then
    raise exception 'round_not_picking' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.challenge_candidates c
    where c.id = p_candidate_id and c.round_id = p_round_id
  ) then
    raise exception 'candidate_not_found' using errcode = 'P0001';
  end if;

  insert into public.challenge_ballots (round_id, board_id, user_id, candidate_id)
  values (p_round_id, v_round.board_id, v_user_id, p_candidate_id)
  on conflict on constraint challenge_ballots_pkey do update
    set candidate_id = excluded.candidate_id;

  perform public.touch_challenge_round(p_round_id);
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.vote_challenge_candidate(uuid, uuid) from public, anon;
grant execute on function public.vote_challenge_candidate(uuid, uuid) to authenticated;

-- Marks the caller ready (or not). The round starts with the last member who
-- gets ready. Being ready for a round that just started changes nothing.
create or replace function public.set_challenge_ready(
  p_round_id uuid,
  p_ready boolean
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id);
begin
  if v_round.phase = 'drawing' and p_ready then
    return public.challenge_state_json(v_round.board_id);
  end if;
  if v_round.phase <> 'picking' then
    raise exception 'round_not_picking' using errcode = 'P0001';
  end if;

  insert into public.challenge_ballots (round_id, board_id, user_id, ready)
  values (p_round_id, v_round.board_id, v_user_id, coalesce(p_ready, false))
  on conflict on constraint challenge_ballots_pkey do update
    set ready = excluded.ready;

  perform public.count_challenge_ballots(p_round_id);
  perform public.touch_challenge_round(p_round_id);
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.set_challenge_ready(uuid, boolean) from public, anon;
grant execute on function public.set_challenge_ready(uuid, boolean) to authenticated;

-- An admin changes the mode or the time before the round starts. Whoever was
-- ready was ready for something else, so everyone confirms again.
create or replace function public.set_challenge_options(
  p_round_id uuid,
  p_mode text,
  p_minutes integer
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id, true);
begin
  if v_round.phase <> 'picking' then
    raise exception 'round_not_picking' using errcode = 'P0001';
  end if;
  if p_mode is null or p_mode not in ('team', 'versus') then
    raise exception 'invalid_round_mode' using errcode = 'P0001';
  end if;
  if p_minutes is null or p_minutes not in (5, 10, 15) then
    raise exception 'invalid_round_minutes' using errcode = 'P0001';
  end if;

  if v_round.mode <> p_mode or v_round.minutes <> p_minutes then
    update public.challenge_rounds r
    set mode = p_mode, minutes = p_minutes
    where r.id = p_round_id;
    update public.challenge_ballots b
    set ready = false
    where b.round_id = p_round_id;
    perform public.touch_challenge_round(p_round_id);
  end if;
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.set_challenge_options(uuid, text, integer) from public, anon;
grant execute on function public.set_challenge_options(uuid, text, integer) to authenticated;

-- An admin starts the round without waiting for everyone. Starting a round
-- that is already being drawn changes nothing.
create or replace function public.start_challenge_round(p_round_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id, true);
begin
  if v_round.phase = 'drawing' then
    return public.challenge_state_json(v_round.board_id);
  end if;
  if v_round.phase <> 'picking' then
    raise exception 'round_not_picking' using errcode = 'P0001';
  end if;
  if (
    select count(*) from public.board_members m where m.board_id = v_round.board_id
  ) < 2 then
    raise exception 'not_enough_members' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.challenge_candidates c where c.round_id = p_round_id
  ) then
    raise exception 'no_candidates' using errcode = 'P0001';
  end if;

  perform public.begin_challenge_drawing(p_round_id);
  perform public.touch_challenge_round(p_round_id);
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.start_challenge_round(uuid) from public, anon;
grant execute on function public.start_challenge_round(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------

-- Votes for 5 more minutes: once per round, in its last 2 minutes, in team
-- mode. Passes with more than half of the members.
create or replace function public.vote_challenge_extension(p_round_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id);
begin
  -- A repeated request: this vote may be the one that passed.
  if v_round.phase = 'drawing' and v_round.extended and exists (
    select 1 from public.challenge_ballots b
    where b.round_id = p_round_id and b.user_id = v_user_id and b.wants_extension
  ) then
    return public.challenge_state_json(v_round.board_id);
  end if;
  if v_round.phase <> 'drawing'
     or v_round.mode <> 'team'
     or v_round.extended
     or now() >= v_round.ends_at
     or now() < v_round.ends_at - interval '2 minutes' then
    raise exception 'extension_not_available' using errcode = 'P0001';
  end if;

  insert into public.challenge_ballots (round_id, board_id, user_id, wants_extension)
  values (p_round_id, v_round.board_id, v_user_id, true)
  on conflict on constraint challenge_ballots_pkey do update
    set wants_extension = true;

  perform public.count_challenge_ballots(p_round_id);
  perform public.touch_challenge_round(p_round_id);
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.vote_challenge_extension(uuid) from public, anon;
grant execute on function public.vote_challenge_extension(uuid) to authenticated;

-- Moves a round whose time is over to the reveal. Every member's app calls
-- this: the first call does it, the others change nothing.
create or replace function public.reveal_challenge_round(p_round_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id);
begin
  if v_round.phase = 'picking' then
    raise exception 'round_not_drawing' using errcode = 'P0001';
  end if;
  if v_round.phase = 'drawing' then
    if now() < v_round.ends_at then
      raise exception 'round_not_over' using errcode = 'P0001';
    end if;
    update public.challenge_rounds r set phase = 'reveal' where r.id = p_round_id;
    perform public.touch_challenge_round(p_round_id);
  end if;
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.reveal_challenge_round(uuid) from public, anon;
grant execute on function public.reveal_challenge_round(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- The next round
-- ---------------------------------------------------------------------------

-- An admin opens the round after p_after_number, with the same mode and time
-- unless told otherwise. When that round is already there (a retry, or two
-- admins at once), nothing changes.
create or replace function public.next_challenge_round(
  p_board_id uuid,
  p_after_number integer,
  p_mode text default null,
  p_minutes integer default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds;
begin
  select r.* into v_round
  from public.challenge_rounds r
  where r.board_id = p_board_id
  order by r.number desc
  limit 1;
  if not found then
    -- Raises not_a_member for a board the caller is not on.
    perform public.lock_board_for_member(p_board_id, v_user_id);
    raise exception 'not_a_challenge' using errcode = 'P0001';
  end if;

  perform public.lock_challenge_round(v_round.id, v_user_id, true);
  -- Again, now that nobody else can open one.
  select r.* into v_round
  from public.challenge_rounds r
  where r.board_id = p_board_id
  order by r.number desc
  limit 1;

  if v_round.number = p_after_number + 1 then
    return public.challenge_state_json(p_board_id);
  end if;
  if v_round.phase not in ('reveal', 'done') then
    raise exception 'round_not_over' using errcode = 'P0001';
  end if;
  if v_round.number >= public.challenge_round_limit() then
    raise exception 'round_limit' using errcode = 'P0001';
  end if;

  update public.challenge_rounds r
  set phase = 'done', revision = r.revision + 1
  where r.id = v_round.id and r.phase = 'reveal';

  perform public.open_challenge_round(
    p_board_id,
    v_round.number + 1,
    coalesce(p_mode, v_round.mode),
    coalesce(p_minutes, v_round.minutes)
  );
  update public.boards b set last_activity_at = now() where b.id = p_board_id;
  return public.challenge_state_json(p_board_id);
end;
$$;

revoke execute on function public.next_challenge_round(uuid, integer, text, integer) from public, anon;
grant execute on function public.next_challenge_round(uuid, integer, text, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- Members leave, boards close
-- ---------------------------------------------------------------------------

-- A member who leaves takes their ballot along. The others may now all be
-- ready, or be a majority for more time. Runs after
-- board_members_finish_vote_after_delete (triggers fire in name order).
create or replace function public.handle_board_member_ballot_removed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_round_id uuid;
begin
  delete from public.challenge_ballots b
  where b.board_id = old.board_id and b.user_id = old.user_id;

  -- Locked already by leave_board / remove_member. Gone when the board itself
  -- is being deleted, closed when that was the last member.
  perform 1
  from public.boards b
  where b.id = old.board_id
    and public.board_is_live(b.status, b.last_activity_at)
  for update;
  if not found then
    return null;
  end if;

  select r.id into v_round_id
  from public.challenge_rounds r
  where r.board_id = old.board_id and r.phase in ('picking', 'drawing');
  if found then
    perform public.count_challenge_ballots(v_round_id);
    update public.challenge_rounds r
    set revision = r.revision + 1
    where r.id = v_round_id;
  end if;
  return null;
end;
$$;

revoke execute on function public.handle_board_member_ballot_removed() from public, anon, authenticated;

create trigger board_members_round_after_delete
  after delete on public.board_members
  for each row
  execute function public.handle_board_member_ballot_removed();

-- Nothing goes on on a closed board, whatever closed it: its last round is
-- done, and every member can see the drawings.
create or replace function public.handle_board_closed_round()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.challenge_rounds r
  set phase = 'done', revision = r.revision + 1
  where r.board_id = new.id and r.phase <> 'done';
  return null;
end;
$$;

revoke execute on function public.handle_board_closed_round() from public, anon, authenticated;

create trigger boards_round_after_close
  after update of status on public.boards
  for each row
  when (old.status = 'active' and new.status <> 'active')
  execute function public.handle_board_closed_round();

-- ---------------------------------------------------------------------------
-- create_board: challenge boards can be created
-- ---------------------------------------------------------------------------
-- The same as in *_board_items.sql, plus the mode and time of the first round
-- of a challenge board. Both are optional, so older apps can keep calling it.

drop function public.create_board(text, text, integer, text);

create function public.create_board(
  p_type text,
  p_title text,
  p_max_players integer,
  p_visibility text,
  p_challenge_mode text default 'team',
  p_challenge_minutes integer default 10
)
returns public.boards
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  -- Line breaks, tabs and repeated spaces become single spaces.
  v_title text := btrim(regexp_replace(p_title, '[[:space:]]+', ' ', 'g'));
  v_board public.boards;
  v_attempt int := 0;
  v_constraint text;
begin
  if p_type is null or p_type not in ('free', 'scrapbook', 'challenge') then
    raise exception 'invalid_type' using errcode = 'P0001';
  end if;
  if p_visibility is null or p_visibility not in ('public', 'private') then
    raise exception 'invalid_visibility' using errcode = 'P0001';
  end if;
  if p_type = 'scrapbook' and p_visibility <> 'private' then
    raise exception 'scrapbook_must_be_private' using errcode = 'P0001';
  end if;
  if v_title is null or char_length(v_title) not between 1 and 40 then
    raise exception 'invalid_title' using errcode = 'P0001';
  end if;
  if p_max_players is null or p_max_players not between 2 and 4 then
    raise exception 'invalid_max_players' using errcode = 'P0001';
  end if;

  -- Serializes this user's create_board calls so two at once cannot both
  -- pass the limit check. No key update does not block inserts that only
  -- reference the profile.
  perform 1 from public.profiles p where p.id = v_user_id for no key update;

  -- Boards the user owns and still belongs to. A board they left keeps
  -- going for the others and no longer counts.
  if (
    select count(*)
    from public.boards b
    join public.board_members m
      on m.board_id = b.id and m.user_id = v_user_id
    where b.owner_id = v_user_id
      and public.board_is_live(b.status, b.last_activity_at)
  ) >= 10 then
    raise exception 'too_many_boards' using errcode = 'P0001';
  end if;

  loop
    v_attempt := v_attempt + 1;
    begin
      insert into public.boards (code, type, title, max_players, visibility, owner_id)
      values (
        public.generate_board_code(), p_type, v_title, p_max_players,
        p_visibility, v_user_id
      )
      returning * into v_board;
      exit;
    exception
      when unique_violation then
        get stacked diagnostics v_constraint = constraint_name;
        if v_constraint <> 'boards_code_key' or v_attempt >= 10 then
          raise;
        end if;
        -- Code collision: try another one.
    end;
  end loop;

  insert into public.board_members (board_id, user_id, role)
  values (v_board.id, v_user_id, 'admin');

  if p_type = 'challenge' then
    perform public.open_challenge_round(
      v_board.id, 1, p_challenge_mode, p_challenge_minutes
    );
  end if;

  return v_board;
end;
$$;

revoke execute on function public.create_board(text, text, integer, text, text, integer) from public, anon;
grant execute on function public.create_board(text, text, integer, text, text, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- quick_match: challenge boards, for apps that can play them
-- ---------------------------------------------------------------------------
-- Apps before 1.2.0 cannot play a challenge and would only take a seat. They
-- call quick_match() without a parameter and get free boards; newer apps pass
-- p_challenges. Otherwise the same as in *_create_boards.sql.

drop function public.quick_match();

create function public.quick_match(p_challenges boolean default false)
returns public.boards
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_types text[] := case
    when p_challenges then array['free', 'challenge']
    else array['free']
  end;
  v_board public.boards;
  v_tried uuid[] := '{}';
  v_attempt int := 0;
begin
  while v_attempt < 8 loop
    v_attempt := v_attempt + 1;

    select b.* into v_board
    from public.boards b
    where b.visibility = 'public'
      and b.type = any (v_types)
      and public.board_is_live(b.status, b.last_activity_at)
      and b.id <> all (v_tried)
      and not exists (
        select 1 from public.board_members m
        where m.board_id = b.id and m.user_id = v_user_id
      )
      and (
        select count(*) from public.board_members m where m.board_id = b.id
      ) < b.max_players
    order by random()
    limit 1
    for update of b skip locked;

    if not found then
      select b.* into v_board
      from public.boards b
      where b.visibility = 'public'
        and b.type = any (v_types)
        and public.board_is_live(b.status, b.last_activity_at)
        and b.id <> all (v_tried)
        and not exists (
          select 1 from public.board_members m
          where m.board_id = b.id and m.user_id = v_user_id
        )
        and (
          select count(*) from public.board_members m where m.board_id = b.id
        ) < b.max_players
      order by random()
      limit 1
      for update of b;

      if not found then
        exit;
      end if;
    end if;

    v_tried := v_tried || v_board.id;

    begin
      -- Re-checks status and seats now that the row is locked.
      return public.add_board_member(v_board, v_user_id);
    exception
      when raise_exception then
        if sqlerrm not in ('board_full', 'board_closed') then
          raise;
        end if;
        -- Someone took the last seat first: try another board.
    end;
  end loop;

  raise exception 'no_board_available' using errcode = 'P0001';
end;
$$;

revoke execute on function public.quick_match(boolean) from public, anon;
grant execute on function public.quick_match(boolean) to authenticated;

notify pgrst, 'reload schema';
