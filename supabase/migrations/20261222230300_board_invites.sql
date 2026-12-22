-- Inviting friends to a board.
--
-- A member of a live private board can invite a friend. The invite waits in the
-- app of the friend; nothing is sent to their phone. Accepting it joins through
-- the same function as the code (add_board_member()), so the seats and the state
-- of the board are checked the same way.
--
-- An invite ends after 7 days, with the board, with the friendship, and when the
-- one who sent it is not on the board any more. Declining is silent: whoever
-- sent it sees it as sent until the 7 days are over, and cannot send it again
-- before.
--
-- Somebody an admin removed from a board can only be invited back by an admin.
-- public.board_removals remembers them for this, from this migration on, until
-- they are on the board again. The code still works for them, as before.
--
-- Clients have no access to the tables below. Everything goes away with the
-- board, and with the account of either side.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   not_friends           the two are not friends
--   invite_private_only   the board is public
--   already_member        they are on the board already
--   removed_by_admin      an admin removed them, and the caller is none
--   invite_not_found      no such invite, or it has ended
--
-- and, as before: not_authenticated, profile_required, not_a_member,
-- board_closed, board_full.

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create or replace function public.board_invite_period()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '7 days';
$$;

revoke execute on function public.board_invite_period() from public, anon, authenticated;

create table public.board_invites (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.boards (id) on delete cascade,
  inviter_id uuid not null references public.profiles (id) on delete cascade,
  invitee_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  -- The one who sent it is not told.
  declined_at timestamptz,

  constraint board_invites_once_key unique (board_id, inviter_id, invitee_id),
  constraint board_invites_not_self check (inviter_id <> invitee_id)
);

comment on table public.board_invites is
  'Friends invited to boards. Internal: declined_at must never reach the inviter.';

create index board_invites_invitee_idx on public.board_invites (invitee_id, created_at);
create index board_invites_inviter_idx on public.board_invites (inviter_id);

create table public.board_removals (
  board_id uuid not null references public.boards (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  removed_at timestamptz not null default now(),

  primary key (board_id, user_id)
);

comment on table public.board_removals is
  'Who an admin removed from a board and is not back. Internal: only for invites.';

create index board_removals_user_idx on public.board_removals (user_id);

-- No policies: only security definer functions use these tables.
alter table public.board_invites enable row level security;
alter table public.board_removals enable row level security;

revoke all on table public.board_invites from public, anon, authenticated;
revoke all on table public.board_removals from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- What changes elsewhere
-- ---------------------------------------------------------------------------

-- As before, plus the removal.
create or replace function public.remove_member(p_board_id uuid, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
set statement_timeout = '60s'
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  -- Before the board, in the order of delete_my_account().
  perform 1 from public.profiles p where p.id = p_user_id for key share;

  if public.lock_board_for_member(p_board_id, v_user_id) <> 'admin' then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;

  if p_user_id = v_user_id then
    raise exception 'cannot_remove_self' using errcode = 'P0001';
  end if;

  delete from public.board_members m
  where m.board_id = p_board_id and m.user_id = p_user_id;

  if not found then
    raise exception 'member_not_found' using errcode = 'P0001';
  end if;

  -- Invites from before do not bring them back. The board may be gone: when
  -- everybody else agreed to delete it, this was the last thing it waited for.
  insert into public.board_removals (board_id, user_id)
  select b.id, p_user_id from public.boards b where b.id = p_board_id
  on conflict (board_id, user_id) do update set removed_at = now();
  delete from public.board_invites i
  where i.board_id = p_board_id and i.invitee_id = p_user_id;
end;
$$;

-- As in *_create_boards.sql, plus the removal and the invites that are over.
create or replace function public.add_board_member(p_board public.boards, p_user_id uuid)
returns public.boards
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_board public.boards;
begin
  if not public.board_is_live(p_board.status, p_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;

  if exists (
    select 1 from public.board_members m
    where m.board_id = p_board.id and m.user_id = p_user_id
  ) then
    return p_board;
  end if;

  if (
    select count(*) from public.board_members m where m.board_id = p_board.id
  ) >= p_board.max_players then
    raise exception 'board_full' using errcode = 'P0001';
  end if;

  insert into public.board_members (board_id, user_id, role)
  values (p_board.id, p_user_id, 'member');

  -- They are back, and whoever invited them got what they wanted.
  delete from public.board_removals r
  where r.board_id = p_board.id and r.user_id = p_user_id;
  delete from public.board_invites i
  where i.board_id = p_board.id and i.invitee_id = p_user_id;

  update public.boards
  set last_activity_at = now()
  where id = p_board.id
  returning * into v_board;

  return v_board;
end;
$$;

-- As in *_board_deletion.sql, plus the invites, and what friends leave behind.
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

  delete from public.board_invites i
  where i.created_at < now() - public.board_invite_period();

  delete from public.username_lookups
  where attempted_at < now() - interval '1 day';

  -- What the limits and the 30 days after a no still need stays.
  delete from public.friend_requests r
  where r.closed_at < now() - interval '1 day'
    and r.created_at < now() - interval '1 day'
    and coalesce(
      r.declined_at < now() - public.friend_decline_period(), true
    );

  return v_count;
end;
$$;

revoke execute on function public.remove_member(uuid, uuid) from public, anon;
grant execute on function public.remove_member(uuid, uuid) to authenticated;
revoke execute on function public.add_board_member(public.boards, uuid) from public, anon, authenticated;
revoke execute on function public.expire_inactive_boards() from public, anon, authenticated;

-- Without the friendship, also because of a block, invites end both ways.
create or replace function public.handle_friendship_ended()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.board_invites i
  where (i.inviter_id = old.user_a and i.invitee_id = old.user_b)
     or (i.inviter_id = old.user_b and i.invitee_id = old.user_a);
  return null;
end;
$$;

revoke execute on function public.handle_friendship_ended() from public, anon, authenticated;

create trigger friendships_after_delete
  after delete on public.friendships
  for each row
  execute function public.handle_friendship_ended();

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- Whether an invite still counts, apart from the seats and the state of the
-- board: those are checked when it is accepted.
create or replace function public.invite_is_open(p_invite public.board_invites)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_invite.declined_at is null
    and p_invite.created_at > now() - public.board_invite_period()
    and exists (
      select 1 from public.board_members m
      where m.board_id = p_invite.board_id
        and m.user_id = p_invite.inviter_id
        and (
          m.role = 'admin'
          or not exists (
            select 1 from public.board_removals r
            where r.board_id = p_invite.board_id
              and r.user_id = p_invite.invitee_id
          )
        )
    );
$$;

revoke execute on function public.invite_is_open(public.board_invites) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- For the app
-- ---------------------------------------------------------------------------

-- Invites a friend to a board of the caller. Inviting them again changes
-- nothing.
create or replace function public.invite_friend(p_board_id uuid, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_role text;
  v_board public.boards;
begin
  perform public.lock_user_pair(v_user_id, p_user_id);
  v_role := public.lock_board_for_member(p_board_id, v_user_id);
  select b.* into v_board from public.boards b where b.id = p_board_id;

  if v_board.visibility <> 'private' then
    raise exception 'invite_private_only' using errcode = 'P0001';
  end if;
  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;
  if not public.are_friends(v_user_id, p_user_id) then
    raise exception 'not_friends' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = p_user_id
  ) then
    raise exception 'already_member' using errcode = 'P0001';
  end if;
  if v_role <> 'admin' and exists (
    select 1 from public.board_removals r
    where r.board_id = p_board_id and r.user_id = p_user_id
  ) then
    raise exception 'removed_by_admin' using errcode = 'P0001';
  end if;
  if (
    select count(*) from public.board_members m where m.board_id = p_board_id
  ) >= v_board.max_players then
    raise exception 'board_full' using errcode = 'P0001';
  end if;

  insert into public.board_invites (board_id, inviter_id, invitee_id)
  values (p_board_id, v_user_id, p_user_id)
  on conflict on constraint board_invites_once_key do update
  set created_at = now(), declined_at = null
  where board_invites.created_at <= now() - public.board_invite_period();
end;
$$;

-- The ids of the friends the caller invited to this board, also of those who
-- declined.
create or replace function public.get_board_invites(p_board_id uuid)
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
    select jsonb_agg(i.invitee_id order by i.created_at, i.id)
    from public.board_invites i
    where i.board_id = p_board_id
      and i.inviter_id = v_user_id
      and i.created_at > now() - public.board_invite_period()
  ), '[]'::jsonb);
end;
$$;

-- The invites the caller can accept, newest first: the id, the board (title,
-- type, member_count and max_players) and who sent it (a person, as in
-- my_friends()).
create or replace function public.my_board_invites()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', i.id,
        'title', b.title,
        'type', b.type,
        'member_count', (
          select count(*) from public.board_members m where m.board_id = b.id
        ),
        'max_players', b.max_players,
        'from', public.person_json(p)
      )
      order by i.created_at desc, i.id
    )
    from public.board_invites i
    join public.boards b on b.id = i.board_id
    join public.profiles p on p.id = i.inviter_id
    where i.invitee_id = v_user_id
      and public.invite_is_open(i)
      and public.board_is_live(b.status, b.last_activity_at)
  ), '[]'::jsonb);
end;
$$;

-- Joins the board of an invite, and returns it.
create or replace function public.accept_board_invite(p_invite_id uuid)
returns public.boards
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_invite public.board_invites;
  v_board public.boards;
begin
  -- The profile before the board, like joining with a code.
  perform 1 from public.profiles p where p.id = v_user_id for no key update;
  select b.* into v_board
  from public.boards b
  where b.id = (
    select i.board_id from public.board_invites i
    where i.id = p_invite_id and i.invitee_id = v_user_id
  )
  for update;

  -- Now that nobody can be removed or invited meanwhile.
  select i.* into v_invite
  from public.board_invites i
  where i.id = p_invite_id and i.invitee_id = v_user_id;
  if v_board.id is null or v_invite.id is null
     or not public.invite_is_open(v_invite) then
    raise exception 'invite_not_found' using errcode = 'P0001';
  end if;

  return public.add_board_member(v_board, v_user_id);
end;
$$;

-- Declines an invite. Nobody is told, and nothing happens when it has ended.
create or replace function public.decline_board_invite(p_invite_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  update public.board_invites i
  set declined_at = now()
  where i.id = p_invite_id
    and i.invitee_id = v_user_id
    and i.declined_at is null;
end;
$$;

-- How many requests and invites wait for an answer, for the badge.
create or replace function public.friend_counts()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  return jsonb_build_object(
    'requests', (
      select count(*) from public.friend_requests r
      where r.receiver_id = v_user_id
        and r.closed_at is null
        and r.declined_at is null
    ),
    'invites', (
      select count(*)
      from public.board_invites i
      join public.boards b on b.id = i.board_id
      where i.invitee_id = v_user_id
        and public.invite_is_open(i)
        and public.board_is_live(b.status, b.last_activity_at)
    )
  );
end;
$$;

revoke execute on function public.invite_friend(uuid, uuid) from public, anon;
revoke execute on function public.get_board_invites(uuid) from public, anon;
revoke execute on function public.my_board_invites() from public, anon;
revoke execute on function public.accept_board_invite(uuid) from public, anon;
revoke execute on function public.decline_board_invite(uuid) from public, anon;
revoke execute on function public.friend_counts() from public, anon;
grant execute on function public.invite_friend(uuid, uuid) to authenticated;
grant execute on function public.get_board_invites(uuid) to authenticated;
grant execute on function public.my_board_invites() to authenticated;
grant execute on function public.accept_board_invite(uuid) to authenticated;
grant execute on function public.decline_board_invite(uuid) to authenticated;
grant execute on function public.friend_counts() to authenticated;

notify pgrst, 'reload schema';
