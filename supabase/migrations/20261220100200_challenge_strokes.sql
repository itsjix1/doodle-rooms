-- Strokes of challenge rounds, and who may see them when.
--
-- Every stroke on a challenge board belongs to a round. A team round has one
-- canvas. In a versus round every member has a drawing of their own
-- (challenge_drawings), and while the round is being drawn nobody else can
-- read its strokes. That holds in three places:
--
--   - the select policy on board_strokes (below), for any direct read;
--   - get_round_strokes(), which applies the same rule, since security
--     definer functions are not subject to the policies;
--   - get_board_strokes(), which never returns strokes of a round.
--
-- The app also sends no strokes over the live channel in a versus round.
--
-- Strokes are accepted until 3 seconds after ends_at, so the last ones drawn
-- in time also arrive in time.
--
-- save_strokes() and get_board_strokes() keep working as before on other
-- boards. On a challenge board save_strokes() raises type_not_available: only
-- apps before 1.2.0 call it there, and they have a message for that code.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   round_time_over   the round ended more than 3 seconds ago
--
-- and those of *_create_board_strokes.sql and *_challenge_rounds.sql.
-- stroke_id_conflict now also covers an id that is used in another round or
-- in someone else's drawing.

create or replace function public.challenge_save_grace()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '3 seconds';
$$;

revoke execute on function public.challenge_save_grace() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

-- One member's drawing in a versus round, made with their first saved stroke.
-- Keeps the drawings of a round apart even after their authors deleted their
-- accounts.
create table public.challenge_drawings (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.challenge_rounds (id) on delete cascade,
  board_id uuid not null references public.boards (id) on delete cascade,
  author_id uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),

  constraint challenge_drawings_round_key unique (round_id, id),
  constraint challenge_drawings_author_key unique (round_id, author_id)
);

comment on table public.challenge_drawings is
  'Drawings of versus rounds, one per member. Read by members, written through save_round_strokes() only.';

create index challenge_drawings_board_idx
  on public.challenge_drawings (board_id);
create index challenge_drawings_author_idx
  on public.challenge_drawings (author_id);

alter table public.challenge_drawings enable row level security;
revoke all on table public.challenge_drawings from anon, authenticated;
grant select on table public.challenge_drawings to authenticated;

-- Who has started drawing is no secret; what they draw is.
create policy "Members can view the drawings of their boards"
  on public.challenge_drawings
  for select
  to authenticated
  using (public.is_board_member(board_id));

alter table public.board_strokes
  -- Null on boards without rounds.
  add column round_id uuid references public.challenge_rounds (id) on delete cascade,
  -- Set in versus rounds.
  add column drawing_id uuid,
  add constraint board_strokes_drawing_fkey
    foreign key (round_id, drawing_id)
    references public.challenge_drawings (round_id, id)
    on delete cascade,
  add constraint board_strokes_drawing_needs_round
    check (drawing_id is null or round_id is not null);

-- Painting order and keyset pagination of one round.
create index board_strokes_round_seq_idx
  on public.board_strokes (round_id, seq)
  where round_id is not null;
create index board_strokes_drawing_idx
  on public.board_strokes (round_id, drawing_id)
  where drawing_id is not null;

-- ---------------------------------------------------------------------------
-- Who may see a stroke
-- ---------------------------------------------------------------------------

-- True when every member may see the strokes of a round: in team mode always,
-- in versus mode from the reveal on. Used by the policy below, so
-- authenticated must be able to run it; it says nothing about rounds of
-- boards the caller is not on.
create or replace function public.round_strokes_public(p_round_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.challenge_rounds r
    where r.id = p_round_id
      and (r.mode = 'team' or r.phase in ('reveal', 'done'))
      and public.is_board_member(r.board_id)
  );
$$;

revoke execute on function public.round_strokes_public(uuid) from public, anon;
grant execute on function public.round_strokes_public(uuid) to authenticated;

drop policy "Members can view the strokes of their boards" on public.board_strokes;

create policy "Members can view the strokes of their boards"
  on public.board_strokes
  for select
  to authenticated
  using (
    public.is_board_member(board_id)
    and (
      round_id is null
      or author_id = (select auth.uid())
      or public.round_strokes_public(round_id)
    )
  );

-- ---------------------------------------------------------------------------
-- Saving
-- ---------------------------------------------------------------------------

-- The checks on the argument itself, before any lock is taken. Limits as
-- described for save_strokes().
create or replace function public.check_strokes_argument(p_strokes jsonb)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare
  c_max_strokes constant int := 300;
  c_max_bytes constant int := 1048576;
  v_stroke jsonb;
begin
  if p_strokes is null or jsonb_typeof(p_strokes) <> 'array' then
    raise exception 'invalid_stroke' using errcode = 'P0001';
  end if;
  if jsonb_array_length(p_strokes) > c_max_strokes then
    raise exception 'too_many_strokes' using errcode = 'P0001';
  end if;
  if octet_length(p_strokes::text) > c_max_bytes then
    raise exception 'payload_too_large' using errcode = 'P0001';
  end if;
  for v_stroke in select e.value from jsonb_array_elements(p_strokes) as e
  loop
    if not public.board_stroke_json_valid(v_stroke) then
      raise exception 'invalid_stroke' using errcode = 'P0001';
    end if;
  end loop;
end;
$$;

-- Adds checked strokes to a board (and a round, and a drawing) whose row the
-- caller has locked, and returns id and seq of every stroke in the request.
create or replace function public.insert_board_strokes(
  p_board_id uuid,
  p_user_id uuid,
  p_round_id uuid,
  p_drawing_id uuid,
  p_strokes jsonb
)
returns table (id uuid, seq bigint)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  c_board_limit constant int := 20000;
  v_ids uuid[];
  v_inserted int;
begin
  v_ids := array(
    select (e.value ->> 'id')::uuid from jsonb_array_elements(p_strokes) as e
  );

  if exists (
    select 1 from public.board_strokes s
    where s.id = any (v_ids)
      and (
        s.board_id <> p_board_id
        or s.round_id is distinct from p_round_id
        or s.drawing_id is distinct from p_drawing_id
      )
  ) then
    raise exception 'stroke_id_conflict' using errcode = 'P0001';
  end if;

  insert into public.board_strokes (
    id, board_id, round_id, drawing_id, author_id, tool, color, width, points
  )
  select
    (e.value ->> 'id')::uuid,
    p_board_id,
    p_round_id,
    p_drawing_id,
    p_user_id,
    e.value ->> 'tool',
    case when e.value ->> 'tool' = 'eraser' then null else upper(e.value ->> 'color') end,
    (e.value ->> 'width')::real,
    e.value -> 'points'
  from jsonb_array_elements(p_strokes) with ordinality as e (value, ordinality)
  -- seq follows the order of the array.
  order by e.ordinality
  on conflict on constraint board_strokes_pkey do nothing;
  get diagnostics v_inserted = row_count;

  if v_inserted > 0 then
    update public.boards b
    set stroke_count = b.stroke_count + v_inserted,
        last_activity_at = now()
    where b.id = p_board_id and b.stroke_count + v_inserted <= c_board_limit;
    if not found then
      -- Rolls the insert back too.
      raise exception 'board_stroke_limit' using errcode = 'P0001';
    end if;
  end if;

  return query
  select s.id, s.seq
  from public.board_strokes s
  where s.board_id = p_board_id and s.id = any (v_ids)
  order by s.seq;
end;
$$;

revoke execute on function public.check_strokes_argument(jsonb) from public, anon, authenticated;
revoke execute on function public.insert_board_strokes(uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- As described in *_create_board_strokes.sql, for boards without rounds.
create or replace function public.save_strokes(
  p_board_id uuid,
  p_strokes jsonb
)
returns table (id uuid, seq bigint)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards;
begin
  perform public.check_strokes_argument(p_strokes);

  -- Locks the board so concurrent saves count strokes one after the other.
  -- No key update: the inserts only need a key share lock on it.
  select b.* into v_board
  from public.boards b
  where b.id = p_board_id
  for no key update;

  -- The same error for a missing board and someone else's board, so ids of
  -- other boards cannot be probed.
  if not found or not exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;
  if v_board.type = 'challenge' then
    raise exception 'type_not_available' using errcode = 'P0001';
  end if;

  return query
  select * from public.insert_board_strokes(
    p_board_id, v_user_id, null, null, p_strokes
  );
end;
$$;

revoke execute on function public.save_strokes(uuid, jsonb) from public, anon;
grant execute on function public.save_strokes(uuid, jsonb) to authenticated;

-- save_strokes() for a round: the same strokes, limits and result. In a
-- versus round they go into the caller's own drawing.
create or replace function public.save_round_strokes(
  p_round_id uuid,
  p_strokes jsonb
)
returns table (id uuid, seq bigint)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds;
  v_drawing_id uuid;
begin
  perform public.check_strokes_argument(p_strokes);
  v_round := public.lock_challenge_round(p_round_id, v_user_id);

  if v_round.started_at is null then
    raise exception 'round_not_drawing' using errcode = 'P0001';
  end if;
  -- Whatever the phase: someone else's app may have asked for the reveal
  -- within those seconds.
  if now() > v_round.ends_at + public.challenge_save_grace() then
    raise exception 'round_time_over' using errcode = 'P0001';
  end if;

  if v_round.mode = 'versus' and jsonb_array_length(p_strokes) > 0 then
    select d.id into v_drawing_id
    from public.challenge_drawings d
    where d.round_id = p_round_id and d.author_id = v_user_id;
    if not found then
      insert into public.challenge_drawings (round_id, board_id, author_id)
      values (p_round_id, v_round.board_id, v_user_id)
      returning challenge_drawings.id into v_drawing_id;
      perform public.touch_challenge_round(p_round_id);
    end if;
  end if;

  return query
  select * from public.insert_board_strokes(
    v_round.board_id, v_user_id, p_round_id, v_drawing_id, p_strokes
  );
end;
$$;

revoke execute on function public.save_round_strokes(uuid, jsonb) from public, anon;
grant execute on function public.save_round_strokes(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- As described in *_create_board_strokes.sql. Strokes of rounds are left out:
-- they are read with get_round_strokes().
create or replace function public.get_board_strokes(
  p_board_id uuid,
  p_after_seq bigint default 0,
  p_limit integer default 1000
)
returns table (
  id uuid,
  seq bigint,
  author_id uuid,
  tool text,
  color text,
  width real,
  points jsonb,
  created_at timestamptz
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
  select s.id, s.seq, s.author_id, s.tool, s.color, s.width, s.points, s.created_at
  from public.board_strokes s
  where s.board_id = p_board_id
    and s.round_id is null
    and s.seq > coalesce(p_after_seq, 0)
  order by s.seq
  limit least(greatest(coalesce(p_limit, 1000), 1), 1000);
end;
$$;

revoke execute on function public.get_board_strokes(uuid, bigint, integer) from public, anon;
grant execute on function public.get_board_strokes(uuid, bigint, integer) to authenticated;

-- One page of a round's strokes, paged like get_board_strokes(). While a
-- versus round is being drawn, only the caller's own.
create or replace function public.get_round_strokes(
  p_round_id uuid,
  p_after_seq bigint default 0,
  p_limit integer default 1000
)
returns table (
  id uuid,
  seq bigint,
  drawing_id uuid,
  author_id uuid,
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
  v_user_id uuid := public.require_board_user();
  v_public boolean := public.round_strokes_public(p_round_id);
begin
  if not exists (
    select 1
    from public.challenge_rounds r
    join public.board_members m
      on m.board_id = r.board_id and m.user_id = v_user_id
    where r.id = p_round_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;

  return query
  select s.id, s.seq, s.drawing_id, s.author_id, s.tool, s.color, s.width, s.points
  from public.board_strokes s
  where s.round_id = p_round_id
    and s.seq > coalesce(p_after_seq, 0)
    and (v_public or s.author_id = v_user_id)
  order by s.seq
  limit least(greatest(coalesce(p_limit, 1000), 1), 1000);
end;
$$;

revoke execute on function public.get_round_strokes(uuid, bigint, integer) from public, anon;
grant execute on function public.get_round_strokes(uuid, bigint, integer) to authenticated;

notify pgrst, 'reload schema';
