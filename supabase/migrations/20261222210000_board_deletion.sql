-- Deleting a board for everyone.
--
-- A board is only deleted when all of its current members agree:
--
--   - Any member can ask for it (request_board_deletion). Asking counts as
--     their yes. A board has at most one open request.
--   - The others answer with vote_board_deletion(). The first no cancels the
--     request. With the last yes the board is deleted at once.
--   - A request that is not answered by everyone within 7 days expires.
--   - After a request of theirs was cancelled or expired, whatever the reason,
--     a member cannot ask again for the same board for 24 hours.
--   - Someone who joins cancels an open request: it was not about them. When
--     a member leaves or is removed their answer goes with them, and if
--     everyone who remains has said yes, the board is deleted.
--   - Someone who is alone on a board deletes it without a vote.
--
-- This holds for live, finished and expired boards alike.
--
-- What goes with the board, in the same transaction: every row that belongs to
-- it (members, strokes, rounds, ideas, drawings, badges, items, votes), and
-- the community posts made from it with their credits, notices and reactions.
-- The files of its photos are listed for the media cleanup, since Storage
-- refuses SQL deletes (see *_board_media_storage.sql).
--
-- What stays:
--
--   deleted_boards   the id of the board and when it was deleted, so that the
--                    app can tell a member why it is gone
--   post_reports     reports of the posts that went with it, for moderation;
--                    they keep the id of the post
--
-- Nothing else has to refuse a deleted board: it has no members, so
-- is_board_member() is false for everyone (tables, Realtime and Storage), and
-- every function answers not_a_member, or board_not_found for its code, as for
-- a board that never existed.
--
-- Clients have no access to the tables below. Members read a request with
-- get_board_deletion().
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   deletion_confirm_alone   the caller is alone on the board, and did not
--                            confirm that it is deleted without a vote
--   deletion_pending         someone else's request is open already
--   deletion_cooldown        the caller asked less than 24 hours ago; the
--                            error detail is the seconds to wait
--   deletion_not_pending     the request was cancelled or has expired
--
-- and, as before: not_authenticated, profile_required, not_a_member.

-- ---------------------------------------------------------------------------
-- Limits
-- ---------------------------------------------------------------------------

-- How long members have to answer.
create or replace function public.board_deletion_period()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '7 days';
$$;

-- How long someone waits before asking again.
create or replace function public.board_deletion_cooldown()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '24 hours';
$$;

revoke execute on function public.board_deletion_period() from public, anon, authenticated;
revoke execute on function public.board_deletion_cooldown() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.board_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.boards (id) on delete cascade,
  -- Null once they deleted their account; the request goes on without them.
  started_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  -- When it was cancelled. Null for an open request, and for one that expired
  -- and was not tidied up yet: open means expires_at is still to come, too.
  closed_at timestamptz
);

comment on table public.board_deletion_requests is
  'Requests to delete a board for everyone. Internal: read and written through functions only.';

-- One open request per board.
create unique index board_deletion_requests_open_key
  on public.board_deletion_requests (board_id)
  where closed_at is null;
create index board_deletion_requests_board_idx
  on public.board_deletion_requests (board_id, started_by);
create index board_deletion_requests_starter_idx
  on public.board_deletion_requests (started_by);

-- Who said yes. There is no row for a no: it ends the request.
create table public.board_deletion_votes (
  request_id uuid not null
    references public.board_deletion_requests (id) on delete cascade,
  board_id uuid not null,
  user_id uuid not null,
  created_at timestamptz not null default now(),

  primary key (request_id, user_id),
  -- Only members vote; a membership that goes away takes its vote along.
  constraint board_deletion_votes_member_fkey
    foreign key (board_id, user_id)
    references public.board_members (board_id, user_id)
    on delete cascade
);

comment on table public.board_deletion_votes is
  'Members who agreed to delete their board. Internal: read and written through functions only.';

create index board_deletion_votes_member_idx
  on public.board_deletion_votes (board_id, user_id);

-- No foreign key: the board is gone. Says nothing about whose board it was.
create table public.deleted_boards (
  board_id uuid primary key,
  deleted_at timestamptz not null default now()
);

comment on table public.deleted_boards is
  'Boards their members deleted. Internal: read through board_deleted_at() only.';

-- No policies: only security definer functions use these tables.
alter table public.board_deletion_requests enable row level security;
alter table public.board_deletion_votes enable row level security;
alter table public.deleted_boards enable row level security;

revoke all on table public.board_deletion_requests from public, anon, authenticated;
revoke all on table public.board_deletion_votes from public, anon, authenticated;
revoke all on table public.deleted_boards from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Reports outlive their post
-- ---------------------------------------------------------------------------
-- They used to go away with it, and so with its board. post_id stays as it is
-- and simply names a post that may be gone. This also holds for boards that go
-- away with an account.

alter table public.post_reports
  drop constraint post_reports_post_id_fkey;

comment on column public.post_reports.post_id is
  'The reported post. No foreign key: the report stays when the post is deleted with its board.';

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- Deletes a board whose row the caller has locked, with everything that
-- belongs to it (see the top of this file).
create or replace function public.erase_board(p_board_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  -- Every file in the folder of the board, also those whose item was never
  -- added. media_cleanup_batch() lists the files named here at once.
  insert into public.board_item_deletions (item_id, path)
  select substr(o.name, 38, 36)::uuid, o.name
  from storage.objects o
  where o.bucket_id = 'board-media'
    -- Every name that starts with "<board_id>/" ('0' comes right after '/').
    and o.name collate "C" >= p_board_id::text || '/'
    and o.name collate "C" < p_board_id::text || '0'
    and public.board_id_from_media_path(o.name) = p_board_id
  on conflict (item_id) do nothing;

  insert into public.deleted_boards (board_id)
  values (p_board_id)
  on conflict (board_id) do nothing;

  -- Everything else references the board, directly or through one of its rows,
  -- and is deleted with it.
  delete from public.boards b where b.id = p_board_id;
end;
$$;

-- The open request of a board; all null when there is none.
create or replace function public.open_board_deletion(p_board_id uuid)
returns public.board_deletion_requests
language sql
stable
security definer
set search_path = ''
as $$
  select r.*
  from public.board_deletion_requests r
  where r.board_id = p_board_id
    and r.closed_at is null
    and r.expires_at > now();
$$;

-- Deletes the board when it has an open request and every member said yes.
-- The caller holds the lock on the board row. Returns true when the board was
-- deleted by this call. A board without members is left alone.
create or replace function public.erase_board_if_agreed(p_board_id uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_request_id uuid := (public.open_board_deletion(p_board_id)).id;
begin
  if v_request_id is null
     or not exists (
       select 1 from public.board_members m where m.board_id = p_board_id
     )
     or exists (
       select 1
       from public.board_members m
       where m.board_id = p_board_id
         and not exists (
           select 1 from public.board_deletion_votes v
           where v.request_id = v_request_id and v.user_id = m.user_id
         )
     ) then
    return false;
  end if;

  perform public.erase_board(p_board_id);
  return true;
end;
$$;

-- What the functions below answer:
--   { "deleted": true, "request": null }              the board is gone
--   { "deleted": false, "request": null }             nobody asked for it
--   { "deleted": false, "request": { "id", "started_by", "created_at",
--       "expires_at", "votes": [user ids of those who said yes] } }
create or replace function public.board_deletion_json(p_board_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'deleted', not exists (
      select 1 from public.boards b where b.id = p_board_id
    ),
    'request', (
      select jsonb_build_object(
        'id', r.id,
        'started_by', r.started_by,
        'created_at', r.created_at,
        'expires_at', r.expires_at,
        'votes', coalesce((
          select jsonb_agg(v.user_id order by v.created_at, v.user_id)
          from public.board_deletion_votes v
          where v.request_id = r.id
        ), '[]'::jsonb)
      )
      from public.open_board_deletion(p_board_id) as r
      where r.id is not null
    )
  );
$$;

revoke execute on function public.erase_board(uuid) from public, anon, authenticated;
revoke execute on function public.open_board_deletion(uuid) from public, anon, authenticated;
revoke execute on function public.erase_board_if_agreed(uuid) from public, anon, authenticated;
revoke execute on function public.board_deletion_json(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Asking and answering
-- ---------------------------------------------------------------------------

-- Asks the members of a board to delete it. The caller has said yes with it.
--
-- Someone who is alone on the board deletes it with this call, but only when
-- p_alone says that they know: others may have left since their app last
-- looked, and asking is not the same as deleting. With others on the board
-- p_alone changes nothing.
--
-- Asking again while the caller's own request is open (a retry) only returns
-- it.
create or replace function public.request_board_deletion(
  p_board_id uuid,
  p_alone boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
-- A full board can outlast the default API timeout, as in delete_my_account().
set statement_timeout = '60s'
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_request public.board_deletion_requests;
  v_wait_until timestamptz;
begin
  -- Locks the board, so that members and answers change one after the other.
  perform public.lock_board_for_member(p_board_id, v_user_id);

  if not exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id <> v_user_id
  ) then
    if not coalesce(p_alone, false) then
      raise exception 'deletion_confirm_alone' using errcode = 'P0001';
    end if;
    perform public.erase_board(p_board_id);
    return public.board_deletion_json(p_board_id);
  end if;

  v_request := public.open_board_deletion(p_board_id);
  if v_request.id is not null then
    if v_request.started_by is distinct from v_user_id then
      raise exception 'deletion_pending' using errcode = 'P0001';
    end if;
    return public.board_deletion_json(p_board_id);
  end if;

  -- Makes room for the new one.
  update public.board_deletion_requests r
  set closed_at = r.expires_at
  where r.board_id = p_board_id and r.closed_at is null;

  select max(r.closed_at) + public.board_deletion_cooldown() into v_wait_until
  from public.board_deletion_requests r
  where r.board_id = p_board_id and r.started_by = v_user_id;
  if v_wait_until > now() then
    raise exception 'deletion_cooldown' using
      errcode = 'P0001',
      detail = greatest(
        1, ceil(extract(epoch from v_wait_until - now()))
      )::integer::text;
  end if;

  insert into public.board_deletion_requests (board_id, started_by, expires_at)
  values (p_board_id, v_user_id, now() + public.board_deletion_period())
  returning * into v_request;
  insert into public.board_deletion_votes (request_id, board_id, user_id)
  values (v_request.id, p_board_id, v_user_id);

  return public.board_deletion_json(p_board_id);
end;
$$;

revoke execute on function public.request_board_deletion(uuid, boolean) from public, anon;
grant execute on function public.request_board_deletion(uuid, boolean) to authenticated;

-- The caller's answer to a request: yes (saying it twice changes nothing), or
-- no, which cancels the request. That also goes for someone who said yes
-- before, and for whoever asked.
--
-- It names the request and not the board, so that a late answer never counts
-- for another request than the one the caller saw. A request that does not
-- exist, or whose board was deleted, reads like someone else's.
create or replace function public.vote_board_deletion(
  p_request_id uuid,
  p_agree boolean
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
set statement_timeout = '60s'
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_board_id uuid;
begin
  select r.board_id into v_board_id
  from public.board_deletion_requests r
  where r.id = p_request_id;
  perform public.lock_board_for_member(v_board_id, v_user_id);

  -- Read again, now that nobody else can change it.
  if (public.open_board_deletion(v_board_id)).id is distinct from p_request_id then
    raise exception 'deletion_not_pending' using errcode = 'P0001';
  end if;

  if coalesce(p_agree, false) then
    insert into public.board_deletion_votes (request_id, board_id, user_id)
    values (p_request_id, v_board_id, v_user_id)
    on conflict on constraint board_deletion_votes_pkey do nothing;
    perform public.erase_board_if_agreed(v_board_id);
  else
    update public.board_deletion_requests r
    set closed_at = now()
    where r.id = p_request_id;
  end if;

  return public.board_deletion_json(v_board_id);
end;
$$;

revoke execute on function public.vote_board_deletion(uuid, boolean) from public, anon;
grant execute on function public.vote_board_deletion(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- The open request of a board the caller is on, and who said yes so far.
create or replace function public.get_board_deletion(p_board_id uuid)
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
  return public.board_deletion_json(p_board_id);
end;
$$;

revoke execute on function public.get_board_deletion(uuid) from public, anon;
grant execute on function public.get_board_deletion(uuid) to authenticated;

-- When a board was deleted by its members; null for any other id. Nobody is a
-- member of it any more, so this cannot check who is asking. It tells someone
-- who knows the random id of a board no more than that it is gone.
create or replace function public.board_deleted_at(p_board_id uuid)
returns timestamptz
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.require_board_user();
  return (
    select d.deleted_at from public.deleted_boards d where d.board_id = p_board_id
  );
end;
$$;

revoke execute on function public.board_deleted_at(uuid) from public, anon;
grant execute on function public.board_deleted_at(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Members come and go
-- ---------------------------------------------------------------------------
-- Triggers, so that this holds whatever adds or removes a member. The board
-- row is locked by then: by add_board_member()'s callers, leave_board(),
-- remove_member() and delete_my_account().

create or replace function public.handle_board_member_added_deletion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.board_deletion_requests r
  set closed_at = now()
  where r.board_id = new.board_id
    and r.closed_at is null
    -- One that expired before closed then, and not now.
    and r.expires_at > now();
  return null;
end;
$$;

create or replace function public.handle_board_member_removed_deletion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- The foreign key does this too, but not necessarily before this trigger.
  delete from public.board_deletion_votes v
  where v.board_id = old.board_id and v.user_id = old.user_id;

  -- Gone already when the board itself is being deleted.
  perform 1 from public.boards b where b.id = old.board_id for update;
  if found then
    perform public.erase_board_if_agreed(old.board_id);
  end if;
  return null;
end;
$$;

revoke execute on function public.handle_board_member_added_deletion() from public, anon, authenticated;
revoke execute on function public.handle_board_member_removed_deletion() from public, anon, authenticated;

create trigger board_members_deletion_after_insert
  after insert on public.board_members
  for each row
  execute function public.handle_board_member_added_deletion();

-- Fires after the other triggers for a member who is gone (they run in the
-- order of their names): those still expect the board to be there.
create trigger board_members_vote_deletion_after_delete
  after delete on public.board_members
  for each row
  execute function public.handle_board_member_removed_deletion();

-- Both can delete a whole board now.
alter function public.leave_board(uuid) set statement_timeout = '60s';
alter function public.remove_member(uuid, uuid) set statement_timeout = '60s';

-- ---------------------------------------------------------------------------
-- Housekeeping
-- ---------------------------------------------------------------------------

-- Run every hour by the "expire-inactive-boards" job. It now also forgets
-- deletion requests that nobody has to wait for any more. Still returns how
-- many boards it expired.
create or replace function public.expire_inactive_boards()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  update public.boards
  set status = 'expired', finished_at = now()
  where status = 'active'
    and last_activity_at <= now() - public.board_inactivity_limit();
  get diagnostics v_count = row_count;

  delete from public.board_join_attempts
  where attempted_at < now() - interval '1 day';

  delete from public.board_item_deletions
  where deleted_at < now() - interval '1 day';

  delete from public.board_deletion_requests r
  where coalesce(r.closed_at, r.expires_at)
    < now() - public.board_deletion_cooldown();

  return v_count;
end;
$$;

revoke execute on function public.expire_inactive_boards() from public, anon, authenticated;

notify pgrst, 'reload schema';
