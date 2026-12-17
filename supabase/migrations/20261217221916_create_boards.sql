-- Boards (rooms) and their members.
--
-- Clients only read these tables (members only, through RLS) and change them
-- through the RPCs below. Other members' profiles are read through
-- get_board_members(), which returns username, display_name and
-- avatar_color only: never birth_date.
--
-- Errors raised for the app use SQLSTATE P0001 with a stable code as the
-- message (PostgREST returns it as `message`):
--
--   not_authenticated     no signed-in user
--   profile_required      the user has no profile yet (account not completed)
--   invalid_type          type is not free, scrapbook or challenge
--   type_not_available    the type exists but cannot be created yet
--   invalid_title         title empty or longer than 40 characters
--   invalid_max_players   max_players not between 2 and 4
--   invalid_visibility    visibility is not public or private
--   scrapbook_must_be_private
--   too_many_boards       the user already owns 10 active boards
--   board_not_found       no board with this code or id (or not visible)
--   board_full            the board already has max_players members
--   board_closed          the board is finished or expired
--   no_board_available    quick match found no public board with a free seat
--   not_a_member          the user is not a member of the board
--   not_admin             the action needs the admin role
--   member_not_found      the target user is not a member of the board
--   cannot_remove_self    admins leave with leave_board, not remove_member
--
-- Inactivity: a board whose last_activity_at is more than 7 days old counts
-- as closed everywhere (joining, quick match, my_boards and the board limit)
-- even before expire_inactive_boards() marks it expired. Schedule that
-- function to keep the status column tidy, for example with pg_cron:
--
--   select cron.schedule('expire-inactive-boards', '17 * * * *',
--                        'select public.expire_inactive_boards()');

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.boards (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  type text not null,
  title text not null,
  max_players integer not null,
  visibility text not null,
  -- Deleting the owner's account deletes their boards, for everyone.
  owner_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'active',
  last_activity_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  finished_at timestamptz,

  constraint boards_code_key unique (code),
  -- 6 characters without the look-alikes 0, O, 1, I and L.
  constraint boards_code_format
    check (code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$'),
  constraint boards_type_check
    check (type in ('free', 'scrapbook', 'challenge')),
  constraint boards_title_length
    check (title = btrim(title) and char_length(title) between 1 and 40),
  constraint boards_max_players_range check (max_players between 2 and 4),
  constraint boards_visibility_check
    check (visibility in ('public', 'private')),
  constraint boards_status_check
    check (status in ('active', 'finished', 'expired')),
  constraint boards_scrapbook_private
    check (type <> 'scrapbook' or visibility = 'private'),
  constraint boards_finished_at_matches_status
    check ((status = 'active') = (finished_at is null))
);

comment on table public.boards is
  'Drawing boards (rooms). Read by members through RLS, changed through RPCs only.';

-- Quick match looks for active public boards.
create index boards_quick_match_idx
  on public.boards (visibility, type, last_activity_at)
  where status = 'active';
create index boards_owner_active_idx
  on public.boards (owner_id)
  where status = 'active';

create table public.board_members (
  board_id uuid not null references public.boards (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role text not null default 'member',
  joined_at timestamptz not null default now(),

  primary key (board_id, user_id),
  constraint board_members_role_check check (role in ('admin', 'member'))
);

create index board_members_user_idx on public.board_members (user_id);

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- How long a board may go without activity before it counts as closed.
create or replace function public.board_inactivity_limit()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '7 days';
$$;

-- True when the board can still be joined and used.
create or replace function public.board_is_live(
  p_status text,
  p_last_activity_at timestamptz
)
returns boolean
language sql
stable
set search_path = ''
as $$
  select p_status = 'active'
     and p_last_activity_at > now() - public.board_inactivity_limit();
$$;

-- A random code from the board code alphabet. Uses gen_random_uuid() as the
-- randomness source (cryptographically strong, no extension needed) with
-- rejection sampling, so every character is equally likely: codes of
-- private boards work like passwords and must not be predictable.
create or replace function public.generate_board_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  c_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';  -- 31
  -- Bytes of a version 4 UUID that are fully random (6 and 8 carry the
  -- version and variant bits).
  c_random_bytes constant int[] := array[0, 1, 2, 3, 4, 5, 7, 9, 10, 11, 12, 13, 14, 15];
  v_code text := '';
  v_bytes bytea;
  v_byte int;
  i int;
begin
  while char_length(v_code) < 6 loop
    v_bytes := uuid_send(gen_random_uuid());
    foreach i in array c_random_bytes loop
      v_byte := get_byte(v_bytes, i);
      -- 248 = 8 * 31: dropping 248-255 removes the modulo bias.
      if v_byte < 248 then
        v_code := v_code || substr(c_alphabet, v_byte % 31 + 1, 1);
        exit when char_length(v_code) = 6;
      end if;
    end loop;
  end loop;
  return v_code;
end;
$$;

-- The signed-in user's id; raises when there is none or no profile yet.
create or replace function public.require_board_user()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.profiles p where p.id = v_user_id) then
    raise exception 'profile_required' using errcode = 'P0001';
  end if;
  return v_user_id;
end;
$$;

revoke execute on function public.board_inactivity_limit() from public, anon, authenticated;
revoke execute on function public.board_is_live(text, timestamptz) from public, anon, authenticated;
revoke execute on function public.generate_board_code() from public, anon, authenticated;
revoke execute on function public.require_board_user() from public, anon, authenticated;

-- Used by the RLS policies below, so authenticated must be able to run it.
-- It only tells the caller whether they themselves are a member. Security
-- definer so the board_members policy does not recurse into itself.
create or replace function public.is_board_member(p_board_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.board_members m
    where m.board_id = p_board_id
      and m.user_id = (select auth.uid())
  );
$$;

revoke execute on function public.is_board_member(uuid) from public, anon;
grant execute on function public.is_board_member(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Keep every board with an admin, and expire empty boards
-- ---------------------------------------------------------------------------
-- Runs after any membership row goes away: leave_board, remove_member, or a
-- profile deletion cascading here. If members remain but none of them is an
-- admin, the earliest-joined member becomes admin. If nobody remains, the
-- board is expired. The board row is locked first so two admins leaving at
-- the same time cannot both skip the promotion.

create or replace function public.handle_board_member_removed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_next_admin uuid;
begin
  -- Gone already when the board itself is being deleted.
  perform 1 from public.boards b where b.id = old.board_id for update;
  if not found then
    return null;
  end if;

  if not exists (
    select 1 from public.board_members m where m.board_id = old.board_id
  ) then
    update public.boards
    set status = 'expired', finished_at = now()
    where id = old.board_id and status = 'active';
    return null;
  end if;

  if not exists (
    select 1
    from public.board_members m
    where m.board_id = old.board_id and m.role = 'admin'
  ) then
    select m.user_id into v_next_admin
    from public.board_members m
    where m.board_id = old.board_id
    order by m.joined_at, m.user_id
    limit 1;

    update public.board_members
    set role = 'admin'
    where board_id = old.board_id and user_id = v_next_admin;
  end if;

  return null;
end;
$$;

revoke execute on function public.handle_board_member_removed() from public, anon, authenticated;

create trigger board_members_after_delete
  after delete on public.board_members
  for each row
  execute function public.handle_board_member_removed();

-- ---------------------------------------------------------------------------
-- Row level security and privileges
-- ---------------------------------------------------------------------------

alter table public.boards enable row level security;
alter table public.board_members enable row level security;

revoke all on table public.boards from anon, authenticated;
revoke all on table public.board_members from anon, authenticated;

grant select on table public.boards to authenticated;
grant select on table public.board_members to authenticated;

create policy "Members can view their boards"
  on public.boards
  for select
  to authenticated
  using (public.is_board_member(id));

create policy "Members can view the members of their boards"
  on public.board_members
  for select
  to authenticated
  using (public.is_board_member(board_id));

-- No insert, update or delete policies: every change goes through the
-- security definer functions below.

-- ---------------------------------------------------------------------------
-- create_board
-- ---------------------------------------------------------------------------

create or replace function public.create_board(
  p_type text,
  p_title text,
  p_max_players integer,
  p_visibility text
)
returns public.boards
language plpgsql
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
  -- Scrapbook and challenge boards come in a later release.
  if p_type <> 'free' then
    raise exception 'type_not_available' using errcode = 'P0001';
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

  return v_board;
end;
$$;

revoke execute on function public.create_board(text, text, integer, text) from public, anon;
grant execute on function public.create_board(text, text, integer, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Joining
-- ---------------------------------------------------------------------------

-- Adds the user to a board whose row the caller has locked. Raises
-- board_closed or board_full; returns the updated board. An existing member
-- gets the board back unchanged, so opening the code of a board you are in
-- simply opens it.
create or replace function public.add_board_member(
  p_board public.boards,
  p_user_id uuid
)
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

  update public.boards
  set last_activity_at = now()
  where id = p_board.id
  returning * into v_board;

  return v_board;
end;
$$;

revoke execute on function public.add_board_member(public.boards, uuid) from public, anon, authenticated;

-- Code from user input: case-insensitive, spaces and dashes ignored.
create or replace function public.normalize_board_code(p_code text)
returns text
language sql
immutable
set search_path = ''
as $$
  select upper(regexp_replace(coalesce(p_code, ''), '[[:space:]-]', '', 'g'));
$$;

revoke execute on function public.normalize_board_code(text) from public, anon, authenticated;

create or replace function public.join_board_by_code(p_code text)
returns public.boards
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_code text := public.normalize_board_code(p_code);
  v_board public.boards;
begin
  -- Works for public and private boards alike: knowing the code is the
  -- invitation.
  select * into v_board
  from public.boards b
  where b.code = v_code
  for update;

  if not found then
    raise exception 'board_not_found' using errcode = 'P0001';
  end if;

  return public.add_board_member(v_board, v_user_id);
end;
$$;

revoke execute on function public.join_board_by_code(text) from public, anon;
grant execute on function public.join_board_by_code(text) to authenticated;

-- Joins a random public board with a free seat. Never a scrapbook (they are
-- private anyway). The candidate row is locked and its seats re-counted
-- under the lock, so two users cannot both take the last seat: the second
-- one moves on to another board. Locked candidates are skipped first so
-- concurrent players spread out; if that finds nothing, one more pass waits
-- for the locks, so a board is never missed only because someone else was
-- joining it at that moment.
create or replace function public.quick_match()
returns public.boards
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards;
  v_tried uuid[] := '{}';
  v_attempt int := 0;
begin
  while v_attempt < 8 loop
    v_attempt := v_attempt + 1;

    select b.* into v_board
    from public.boards b
    where b.visibility = 'public'
      and b.type in ('free', 'challenge')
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
        and b.type in ('free', 'challenge')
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

revoke execute on function public.quick_match() from public, anon;
grant execute on function public.quick_match() to authenticated;

-- ---------------------------------------------------------------------------
-- Leaving and managing members
-- ---------------------------------------------------------------------------

-- Locks the board and returns the caller's role in it; raises when the
-- board does not exist or the caller is not a member (the same error for
-- both, so ids of other boards cannot be probed).
create or replace function public.lock_board_for_member(
  p_board_id uuid,
  p_user_id uuid
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text;
begin
  perform 1 from public.boards b where b.id = p_board_id for update;

  select m.role into v_role
  from public.board_members m
  where m.board_id = p_board_id and m.user_id = p_user_id;

  if v_role is null then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  return v_role;
end;
$$;

revoke execute on function public.lock_board_for_member(uuid, uuid) from public, anon, authenticated;

-- The trigger handle_board_member_removed() promotes the next admin or
-- expires the board when the last member leaves.
create or replace function public.leave_board(p_board_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  perform public.lock_board_for_member(p_board_id, v_user_id);

  delete from public.board_members m
  where m.board_id = p_board_id and m.user_id = v_user_id;
end;
$$;

revoke execute on function public.leave_board(uuid) from public, anon;
grant execute on function public.leave_board(uuid) to authenticated;

create or replace function public.promote_member(
  p_board_id uuid,
  p_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if public.lock_board_for_member(p_board_id, v_user_id) <> 'admin' then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;

  update public.board_members m
  set role = 'admin'
  where m.board_id = p_board_id and m.user_id = p_user_id;

  if not found then
    raise exception 'member_not_found' using errcode = 'P0001';
  end if;
end;
$$;

revoke execute on function public.promote_member(uuid, uuid) from public, anon;
grant execute on function public.promote_member(uuid, uuid) to authenticated;

-- A removed user can join again with the board code: there are no bans yet.
-- When bans are added, record them here and check them in
-- join_board_by_code().
create or replace function public.remove_member(
  p_board_id uuid,
  p_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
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
end;
$$;

revoke execute on function public.remove_member(uuid, uuid) from public, anon;
grant execute on function public.remove_member(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- The caller's live boards, most recent activity first.
create or replace function public.my_boards()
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
  created_at timestamptz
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
    b.last_activity_at, b.created_at
  from public.board_members m
  join public.boards b on b.id = m.board_id
  where m.user_id = v_user_id
    and public.board_is_live(b.status, b.last_activity_at)
  order by b.last_activity_at desc, b.created_at desc;
end;
$$;

revoke execute on function public.my_boards() from public, anon;
grant execute on function public.my_boards() to authenticated;

-- Members of a board with their public profile fields. Never birth_date.
create or replace function public.get_board_members(p_board_id uuid)
returns table (
  user_id uuid,
  role text,
  joined_at timestamptz,
  username text,
  display_name text,
  avatar_color text
)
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

  return query
  select m.user_id, m.role, m.joined_at, p.username, p.display_name, p.avatar_color
  from public.board_members m
  join public.profiles p on p.id = m.user_id
  where m.board_id = p_board_id
  order by m.joined_at, m.user_id;
end;
$$;

revoke execute on function public.get_board_members(uuid) from public, anon;
grant execute on function public.get_board_members(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Housekeeping
-- ---------------------------------------------------------------------------

-- Marks boards without activity for 7 days as expired. For a scheduler
-- (see the top of this file), not for clients. Returns how many it expired.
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
  return v_count;
end;
$$;

revoke execute on function public.expire_inactive_boards() from public, anon, authenticated;
