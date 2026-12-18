-- Voting to finish a board, and the list of finished boards.
--
-- Any member of a live board can vote to finish it. The board finishes as
-- soon as the votes are more than half of its current members (1 of 1,
-- 2 of 2, 2 of 3, 3 of 4): status becomes 'finished' and finished_at is
-- set. A finished board is closed like an expired one: save_strokes and
-- joining refuse it (board_closed), and members can still read it.
--
-- When a member leaves or is removed, their vote goes with them and the
-- majority is checked again against the members that remain.
--
-- Clients read the votes of their boards through RLS and change them only
-- through vote_finish() and cancel_finish_vote(). Errors are the codes of
-- the boards migration: not_authenticated, profile_required, not_a_member,
-- board_closed.

-- ---------------------------------------------------------------------------
-- Table
-- ---------------------------------------------------------------------------

create table public.board_finish_votes (
  board_id uuid not null,
  user_id uuid not null,
  created_at timestamptz not null default now(),

  primary key (board_id, user_id),
  -- Only members vote; a membership that goes away takes its vote along.
  constraint board_finish_votes_member_fkey
    foreign key (board_id, user_id)
    references public.board_members (board_id, user_id)
    on delete cascade
);

comment on table public.board_finish_votes is
  'Votes to finish a board. Read by members, written through vote_finish() and cancel_finish_vote() only.';

alter table public.board_finish_votes enable row level security;

revoke all on table public.board_finish_votes from anon, authenticated;
grant select on table public.board_finish_votes to authenticated;

create policy "Members can view the finish votes of their boards"
  on public.board_finish_votes
  for select
  to authenticated
  using (public.is_board_member(board_id));

-- No insert, update or delete policies: votes change through the functions
-- below only.

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- Finishes the board when it is live and its votes are more than half of
-- its members. The caller holds the lock on the board row. Returns true
-- when the board was finished by this call.
create or replace function public.finish_board_if_majority(p_board_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_board public.boards;
  v_members integer;
  v_votes integer;
begin
  select * into v_board from public.boards b where b.id = p_board_id;
  if not found
     or not public.board_is_live(v_board.status, v_board.last_activity_at) then
    return false;
  end if;

  select count(*)::integer into v_members
  from public.board_members m
  where m.board_id = p_board_id;

  select count(*)::integer into v_votes
  from public.board_finish_votes v
  where v.board_id = p_board_id;

  if v_members = 0 or v_votes * 2 <= v_members then
    return false;
  end if;

  update public.boards
  set status = 'finished', finished_at = now()
  where id = p_board_id;
  return true;
end;
$$;

-- Votes, members and board status as the voting functions return them.
create or replace function public.board_finish_state(
  p_board_id uuid,
  p_user_id uuid
)
returns table (
  status text,
  vote_count integer,
  member_count integer,
  voted boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    b.status,
    (select count(*)::integer from public.board_finish_votes v
      where v.board_id = b.id),
    (select count(*)::integer from public.board_members m
      where m.board_id = b.id),
    exists (
      select 1 from public.board_finish_votes v
      where v.board_id = b.id and v.user_id = p_user_id
    )
  from public.boards b
  where b.id = p_board_id;
$$;

revoke execute on function public.finish_board_if_majority(uuid) from public, anon, authenticated;
revoke execute on function public.board_finish_state(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Leaving or being removed takes the vote away
-- ---------------------------------------------------------------------------
-- The foreign key already deletes the vote; deleting it here too keeps the
-- count right whatever order the triggers run in. Runs after
-- board_members_after_delete (triggers fire in name order), which expires
-- a board left empty, so an empty board is never "finished".

create or replace function public.handle_board_member_vote_removed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.board_finish_votes v
  where v.board_id = old.board_id and v.user_id = old.user_id;

  -- Locked already by leave_board / remove_member; a no-op when the board
  -- itself is being deleted.
  perform 1 from public.boards b where b.id = old.board_id for update;
  if found then
    perform public.finish_board_if_majority(old.board_id);
  end if;
  return null;
end;
$$;

revoke execute on function public.handle_board_member_vote_removed() from public, anon, authenticated;

create trigger board_members_finish_vote_after_delete
  after delete on public.board_members
  for each row
  execute function public.handle_board_member_vote_removed();

-- ---------------------------------------------------------------------------
-- vote_finish / cancel_finish_vote
-- ---------------------------------------------------------------------------

-- Adds the caller's vote to finish the board (voting twice changes
-- nothing) and finishes the board when the votes are a majority. Returns
-- the board status, the votes, the members, and whether the caller voted.
create or replace function public.vote_finish(p_board_id uuid)
returns table (
  status text,
  vote_count integer,
  member_count integer,
  voted boolean
)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards;
begin
  -- Locks the board; not_a_member for a missing board too.
  perform public.lock_board_for_member(p_board_id, v_user_id);

  select * into v_board from public.boards b where b.id = p_board_id;
  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;

  insert into public.board_finish_votes (board_id, user_id)
  values (p_board_id, v_user_id)
  on conflict on constraint board_finish_votes_pkey do nothing;

  perform public.finish_board_if_majority(p_board_id);

  return query select * from public.board_finish_state(p_board_id, v_user_id);
end;
$$;

revoke execute on function public.vote_finish(uuid) from public, anon;
grant execute on function public.vote_finish(uuid) to authenticated;

-- Takes the caller's vote back (no vote: nothing changes). Only on a live
-- board: a finished board stays finished.
create or replace function public.cancel_finish_vote(p_board_id uuid)
returns table (
  status text,
  vote_count integer,
  member_count integer,
  voted boolean
)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards;
begin
  perform public.lock_board_for_member(p_board_id, v_user_id);

  select * into v_board from public.boards b where b.id = p_board_id;
  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;

  delete from public.board_finish_votes v
  where v.board_id = p_board_id and v.user_id = v_user_id;

  return query select * from public.board_finish_state(p_board_id, v_user_id);
end;
$$;

revoke execute on function public.cancel_finish_vote(uuid) from public, anon;
grant execute on function public.cancel_finish_vote(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- my_finished_boards
-- ---------------------------------------------------------------------------

-- The caller's finished boards, newest first, at most p_limit (1 to 50) per
-- page. For the next page pass finished_at and id of the last row as
-- p_before_finished_at and p_before_id.
create or replace function public.my_finished_boards(
  p_limit integer default 20,
  p_before_finished_at timestamptz default null,
  p_before_id uuid default null
)
returns table (
  id uuid,
  code text,
  type text,
  title text,
  max_players integer,
  visibility text,
  status text,
  owner_id uuid,
  role text,
  member_count integer,
  last_activity_at timestamptz,
  created_at timestamptz,
  finished_at timestamptz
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
  return query
  select
    b.id, b.code, b.type, b.title, b.max_players, b.visibility, b.status,
    b.owner_id, m.role,
    (select count(*)::integer from public.board_members c where c.board_id = b.id),
    b.last_activity_at, b.created_at, b.finished_at
  from public.board_members m
  join public.boards b on b.id = m.board_id
  where m.user_id = v_user_id
    and b.status = 'finished'
    and (
      p_before_finished_at is null
      or (b.finished_at, b.id) < (
        p_before_finished_at,
        coalesce(p_before_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
      )
    )
  order by b.finished_at desc, b.id desc
  limit least(greatest(coalesce(p_limit, 20), 1), 50);
end;
$$;

revoke execute on function public.my_finished_boards(integer, timestamptz, uuid) from public, anon;
grant execute on function public.my_finished_boards(integer, timestamptz, uuid) to authenticated;
