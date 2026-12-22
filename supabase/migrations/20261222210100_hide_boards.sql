-- "Remove from my list": a member hides a board that is over, for themselves.
--
-- They stay a member and nothing changes for the others, who cannot see it
-- either. A live board cannot be hidden: the app offers to leave it instead.
--
-- my_boards() and my_finished_boards() leave hidden boards out. They now also
-- say whether a request to delete the board is open (see *_board_deletion.sql):
--
--   deletion_pending   there is an open request
--   deletion_voted     the caller has said yes to it
--
-- App versions that do not know these columns ignore them.
--
-- New error code (SQLSTATE P0001, code as the message):
--
--   board_still_live   the board is not over yet
--
-- and, as before: not_authenticated, profile_required, not_a_member.

alter table public.board_members
  add column hidden_at timestamptz;

comment on column public.board_members.hidden_at is
  'When this member took the board off their list; null while it is on it. Not readable for clients.';

-- Members can read the rows of the other members, but not this column. No app
-- version reads the table directly.
revoke select on table public.board_members from authenticated;
grant select (board_id, user_id, role, joined_at)
  on table public.board_members to authenticated;

-- ---------------------------------------------------------------------------
-- hide_board / unhide_board
-- ---------------------------------------------------------------------------

-- Takes a board off the caller's list. Doing it twice changes nothing.
create or replace function public.hide_board(p_board_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  perform public.lock_board_for_member(p_board_id, v_user_id);

  if exists (
    select 1 from public.boards b
    where b.id = p_board_id
      and public.board_is_live(b.status, b.last_activity_at)
  ) then
    raise exception 'board_still_live' using errcode = 'P0001';
  end if;

  update public.board_members m
  set hidden_at = now()
  where m.board_id = p_board_id
    and m.user_id = v_user_id
    and m.hidden_at is null;
end;
$$;

-- Puts it back.
create or replace function public.unhide_board(p_board_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  perform public.lock_board_for_member(p_board_id, v_user_id);

  update public.board_members m
  set hidden_at = null
  where m.board_id = p_board_id and m.user_id = v_user_id;
end;
$$;

revoke execute on function public.hide_board(uuid) from public, anon;
revoke execute on function public.unhide_board(uuid) from public, anon;
grant execute on function public.hide_board(uuid) to authenticated;
grant execute on function public.unhide_board(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- The lists
-- ---------------------------------------------------------------------------
-- The columns of a function can only change by creating it again.

drop function public.my_boards();

-- As in *_create_boards.sql, without hidden boards and with the two columns
-- described above.
create function public.my_boards()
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
  deletion_pending boolean,
  deletion_voted boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  return query
  select
    b.id, b.code, b.type, b.title, b.max_players, b.visibility, b.status,
    b.owner_id, m.role,
    (select count(*)::integer from public.board_members c where c.board_id = b.id),
    b.last_activity_at, b.created_at,
    r.id is not null,
    exists (
      select 1 from public.board_deletion_votes v
      where v.request_id = r.id and v.user_id = v_user_id
    )
  from public.board_members m
  join public.boards b on b.id = m.board_id
  left join public.board_deletion_requests r
    on r.board_id = b.id and r.closed_at is null and r.expires_at > now()
  where m.user_id = v_user_id
    and m.hidden_at is null
    and public.board_is_live(b.status, b.last_activity_at)
  order by b.last_activity_at desc, b.created_at desc;
end;
$$;

revoke execute on function public.my_boards() from public, anon;
grant execute on function public.my_boards() to authenticated;

drop function public.my_finished_boards(integer, timestamptz, uuid);

-- As in *_board_finish_votes.sql, with the same changes.
create function public.my_finished_boards(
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
  finished_at timestamptz,
  deletion_pending boolean,
  deletion_voted boolean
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
    b.last_activity_at, b.created_at, b.finished_at,
    r.id is not null,
    exists (
      select 1 from public.board_deletion_votes v
      where v.request_id = r.id and v.user_id = v_user_id
    )
  from public.board_members m
  join public.boards b on b.id = m.board_id
  left join public.board_deletion_requests r
    on r.board_id = b.id and r.closed_at is null and r.expires_at > now()
  where m.user_id = v_user_id
    and m.hidden_at is null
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

notify pgrst, 'reload schema';
