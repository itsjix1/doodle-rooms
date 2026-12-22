-- Friends and blocks.
--
-- A request names one person: by their exact username, or a member of a board
-- both are on. There is no search and there are no suggestions. The other one
-- accepts or declines; when both ask each other, that is a yes from both.
--
-- What the other side learns:
--
--   * Declining is silent. For the sender the request stays open, and they can
--     take it back like any other. For 30 days nothing they send arrives: a new
--     request looks sent to them and is kept as declined.
--   * Blocking is silent too. It ends the friendship and what is open between
--     the two, both ways. To the blocked person the other one is unavailable,
--     like a username nobody has. Boards they share stay as they are.
--
-- Whoever knows a username only gets to know that it exists: a request that was
-- sent shows the username, not the name or the avatar behind it.
--
-- Friends see each other's showcase (get_profile_showcase()) and can invite each
-- other to boards (*_board_invites.sql). There is no online status, and nothing
-- says when somebody was here or since when they are friends.
--
-- Quick match does not bring two people together when one blocked the other.
--
-- Clients have no access to the tables below. Everything goes away with the
-- account of either side.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   user_unavailable     no such user, or one the caller cannot ask: they
--                        blocked the caller, or share no board with them
--   too_many_lookups     30 usernames that did not work within an hour; the
--                        error detail is the seconds to wait
--   request_limit        20 requests within 24 hours; the detail is the seconds
--                        to wait
--   cannot_add_self      the caller named themselves
--   already_friends      they are friends already
--   user_blocked         the caller blocked this user
--   friend_limit         the caller has 200 friends
--   friend_limit_other   the other one has 200 friends
--   request_not_found    no such request, or it is not open any more
--
-- and, as before: not_authenticated, profile_required, showcase_not_visible.

-- ---------------------------------------------------------------------------
-- Limits
-- ---------------------------------------------------------------------------

create or replace function public.friend_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 200;
$$;

-- Requests within 24 hours, also those that were taken back.
create or replace function public.friend_request_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 20;
$$;

-- How long nothing arrives after a request was declined.
create or replace function public.friend_decline_period()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '30 days';
$$;

-- Usernames that did not work, within an hour.
create or replace function public.username_lookup_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 30;
$$;

revoke execute on function public.friend_limit() from public, anon, authenticated;
revoke execute on function public.friend_request_limit() from public, anon, authenticated;
revoke execute on function public.friend_decline_period() from public, anon, authenticated;
revoke execute on function public.username_lookup_limit() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

-- One row for each pair, the smaller id first.
create table public.friendships (
  user_a uuid not null references public.profiles (id) on delete cascade,
  user_b uuid not null references public.profiles (id) on delete cascade,

  primary key (user_a, user_b),
  constraint friendships_order check (user_a < user_b)
);

comment on table public.friendships is
  'Who is friends with whom. Internal: read and written through functions only.';

create index friendships_user_b_idx on public.friendships (user_b);

create table public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles (id) on delete cascade,
  receiver_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  -- When the receiver said no. The sender is not told: their request stays
  -- open. A request sent within the 30 days after it takes the date over.
  declined_at timestamptz,
  -- Accepted, taken back, or ended by a block.
  closed_at timestamptz,

  constraint friend_requests_not_self check (sender_id <> receiver_id)
);

comment on table public.friend_requests is
  'Friend requests. Internal: declined_at must never reach the sender.';

create unique index friend_requests_open_key
  on public.friend_requests (sender_id, receiver_id)
  where closed_at is null;
create index friend_requests_sender_idx
  on public.friend_requests (sender_id, created_at);
create index friend_requests_receiver_idx
  on public.friend_requests (receiver_id, sender_id);

create table public.user_blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),

  primary key (blocker_id, blocked_id),
  constraint user_blocks_not_self check (blocker_id <> blocked_id)
);

comment on table public.user_blocks is
  'Who blocked whom. Internal: the blocked person must never learn it.';

create index user_blocks_blocked_idx on public.user_blocks (blocked_id);

create table public.username_lookups (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  attempted_at timestamptz not null default now()
);

comment on table public.username_lookups is
  'Usernames that did not work, for the limit. What was typed is not kept.';

create index username_lookups_user_idx
  on public.username_lookups (user_id, attempted_at);

-- No policies: only security definer functions use these tables.
alter table public.friendships enable row level security;
alter table public.friend_requests enable row level security;
alter table public.user_blocks enable row level security;
alter table public.username_lookups enable row level security;

revoke all on table public.friendships from public, anon, authenticated;
revoke all on table public.friend_requests from public, anon, authenticated;
revoke all on table public.user_blocks from public, anon, authenticated;
revoke all on table public.username_lookups from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

create or replace function public.are_friends(p_user_id uuid, p_other_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.friendships f
    where f.user_a = least(p_user_id, p_other_id)
      and f.user_b = greatest(p_user_id, p_other_id)
  );
$$;

-- True when either of the two blocked the other.
create or replace function public.is_blocked_pair(p_user_id uuid, p_other_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = p_user_id and b.blocked_id = p_other_id)
       or (b.blocker_id = p_other_id and b.blocked_id = p_user_id)
  );
$$;

create or replace function public.share_a_board(p_user_id uuid, p_other_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.board_members mine
    join public.board_members theirs on theirs.board_id = mine.board_id
    where mine.user_id = p_user_id and theirs.user_id = p_other_id
  );
$$;

create or replace function public.friend_count(p_user_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select (
    (select count(*) from public.friendships f where f.user_a = p_user_id)
    + (select count(*) from public.friendships f where f.user_b = p_user_id)
  )::integer;
$$;

-- Everything between two users happens one at a time, and so does everything
-- that counts for the limits of either. Always in the same order, so that two
-- people who ask each other do not wait for each other.
create or replace function public.lock_user_pair(p_user_id uuid, p_other_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform 1
  from public.profiles p
  where p.id in (p_user_id, p_other_id)
  order by p.id
  for no key update;
end;
$$;

-- Makes two users friends and closes their requests. The pair is locked.
create or replace function public.add_friendship(p_user_id uuid, p_other_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.friend_count(p_user_id) >= public.friend_limit() then
    raise exception 'friend_limit' using errcode = 'P0001';
  end if;
  if public.friend_count(p_other_id) >= public.friend_limit() then
    raise exception 'friend_limit_other' using errcode = 'P0001';
  end if;

  insert into public.friendships (user_a, user_b)
  values (least(p_user_id, p_other_id), greatest(p_user_id, p_other_id))
  on conflict do nothing;

  -- An earlier no is over, too.
  update public.friend_requests r
  set closed_at = coalesce(r.closed_at, now()), declined_at = null
  where (r.sender_id = p_user_id and r.receiver_id = p_other_id)
     or (r.sender_id = p_other_id and r.receiver_id = p_user_id);
end;
$$;

-- Sends a request to somebody the caller may ask. The pair is locked.
-- Returns "friends" when it answered a request of theirs, else "requested".
create or replace function public.place_friend_request(p_user_id uuid, p_other_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sent integer;
  v_oldest timestamptz;
  v_declined_at timestamptz;
begin
  if public.are_friends(p_user_id, p_other_id) then
    raise exception 'already_friends' using errcode = 'P0001';
  end if;

  if exists (
    select 1 from public.friend_requests r
    where r.sender_id = p_other_id
      and r.receiver_id = p_user_id
      and r.closed_at is null
  ) then
    perform public.add_friendship(p_user_id, p_other_id);
    return 'friends';
  end if;

  -- One that was declined more than 30 days ago can be sent again.
  update public.friend_requests r
  set closed_at = now()
  where r.sender_id = p_user_id
    and r.receiver_id = p_other_id
    and r.closed_at is null
    and r.declined_at <= now() - public.friend_decline_period();
  if exists (
    select 1 from public.friend_requests r
    where r.sender_id = p_user_id
      and r.receiver_id = p_other_id
      and r.closed_at is null
  ) then
    return 'requested';
  end if;

  if public.friend_count(p_user_id) >= public.friend_limit() then
    raise exception 'friend_limit' using errcode = 'P0001';
  end if;

  select count(*), min(r.created_at) into v_sent, v_oldest
  from public.friend_requests r
  where r.sender_id = p_user_id
    and r.created_at > now() - interval '24 hours';
  if v_sent >= public.friend_request_limit() then
    raise exception 'request_limit' using
      errcode = 'P0001',
      detail = greatest(
        1, ceil(extract(epoch from v_oldest + interval '24 hours' - now()))
      )::integer::text;
  end if;

  -- Within the 30 days after a no, it is kept as declined from the start.
  select max(r.declined_at) into v_declined_at
  from public.friend_requests r
  where r.sender_id = p_user_id
    and r.receiver_id = p_other_id
    and r.declined_at > now() - public.friend_decline_period();

  insert into public.friend_requests (sender_id, receiver_id, declined_at)
  values (p_user_id, p_other_id, v_declined_at);
  return 'requested';
end;
$$;

-- What a friend, or somebody who gets a request, sees of a user.
create or replace function public.person_json(p_profile public.profiles)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'user_id', p_profile.id,
    'username', p_profile.username,
    'display_name', p_profile.display_name
  ) || public.avatar_json(p_profile);
$$;

revoke execute on function public.are_friends(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.is_blocked_pair(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.share_a_board(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.friend_count(uuid) from public, anon, authenticated;
revoke execute on function public.lock_user_pair(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.add_friendship(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.place_friend_request(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.person_json(public.profiles) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Requests
-- ---------------------------------------------------------------------------

-- Asks the user with exactly this username. Returns {"state": "requested"}, or
-- "friends" when it answered a request of theirs.
--
-- A username that does not work counts for the limit, so user_unavailable is
-- not raised: that would undo the count. The function sets the status of the
-- response and returns what the API sends for an error (see
-- *_join_attempt_limit.sql).
create or replace function public.request_friend_by_username(p_username text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_other_id uuid;
  v_failed integer;
  v_oldest timestamptz;
begin
  select p.id into v_other_id
  from public.profiles p
  where p.username = lower(btrim(p_username, E' \t\r\n'));

  perform public.lock_user_pair(v_user_id, v_other_id);

  if v_other_id = v_user_id then
    raise exception 'cannot_add_self' using errcode = 'P0001';
  end if;

  -- Before anything about the other one, so that it says nothing about them.
  select count(*), min(l.attempted_at) into v_failed, v_oldest
  from public.username_lookups l
  where l.user_id = v_user_id
    and l.attempted_at > now() - interval '1 hour';
  if v_failed >= public.username_lookup_limit() then
    raise exception 'too_many_lookups' using
      errcode = 'P0001',
      detail = greatest(
        1, ceil(extract(epoch from v_oldest + interval '1 hour' - now()))
      )::integer::text;
  end if;

  if exists (
    select 1 from public.user_blocks b
    where b.blocker_id = v_user_id and b.blocked_id = v_other_id
  ) then
    raise exception 'user_blocked' using errcode = 'P0001';
  end if;

  -- Somebody who blocked the caller looks like nobody, and counts like it. So
  -- does an account that was deleted since it was found.
  if public.is_blocked_pair(v_user_id, v_other_id)
     or not exists (select 1 from public.profiles p where p.id = v_other_id) then
    insert into public.username_lookups (user_id) values (v_user_id);
    perform set_config('response.status', '400', true);
    return jsonb_build_object(
      'code', 'P0001',
      'message', 'user_unavailable',
      'details', null,
      'hint', null
    );
  end if;

  return jsonb_build_object(
    'state', public.place_friend_request(v_user_id, v_other_id)
  );
end;
$$;

-- The same for a member of a board both are on.
create or replace function public.request_friend(p_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_user_id = v_user_id then
    raise exception 'cannot_add_self' using errcode = 'P0001';
  end if;
  perform public.lock_user_pair(v_user_id, p_user_id);

  if exists (
    select 1 from public.user_blocks b
    where b.blocker_id = v_user_id and b.blocked_id = p_user_id
  ) then
    raise exception 'user_blocked' using errcode = 'P0001';
  end if;
  if public.is_blocked_pair(v_user_id, p_user_id)
     or not public.share_a_board(v_user_id, p_user_id) then
    raise exception 'user_unavailable' using errcode = 'P0001';
  end if;

  return jsonb_build_object(
    'state', public.place_friend_request(v_user_id, p_user_id)
  );
end;
$$;

-- Answers a request the caller got.
create or replace function public.answer_friend_request(
  p_request_id uuid,
  p_accept boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_sender_id uuid;
begin
  select r.sender_id into v_sender_id
  from public.friend_requests r
  where r.id = p_request_id and r.receiver_id = v_user_id;
  if v_sender_id is not null then
    perform public.lock_user_pair(v_user_id, v_sender_id);
  end if;

  -- Again, now that nothing else changes it.
  if not exists (
    select 1 from public.friend_requests r
    where r.id = p_request_id
      and r.receiver_id = v_user_id
      and r.closed_at is null
      and r.declined_at is null
  ) then
    raise exception 'request_not_found' using errcode = 'P0001';
  end if;

  if coalesce(p_accept, false) then
    perform public.add_friendship(v_user_id, v_sender_id);
  else
    update public.friend_requests r
    set declined_at = now()
    where r.id = p_request_id;
  end if;
end;
$$;

-- Takes a request of the caller back. Nothing happens when it is not open any
-- more. One that was declined is taken back the same way.
create or replace function public.cancel_friend_request(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  update public.friend_requests r
  set closed_at = now()
  where r.id = p_request_id
    and r.sender_id = v_user_id
    and r.closed_at is null;
end;
$$;

-- ---------------------------------------------------------------------------
-- Friends and blocks
-- ---------------------------------------------------------------------------

create or replace function public.remove_friend(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  perform public.lock_user_pair(v_user_id, p_user_id);
  delete from public.friendships f
  where f.user_a = least(v_user_id, p_user_id)
    and f.user_b = greatest(v_user_id, p_user_id);
end;
$$;

-- Blocks somebody the caller met: a member of a shared board, a friend, or
-- somebody one of them asked. Blocking twice changes nothing.
create or replace function public.block_user(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_user_id = v_user_id then
    raise exception 'user_unavailable' using errcode = 'P0001';
  end if;
  perform public.lock_user_pair(v_user_id, p_user_id);

  if exists (
    select 1 from public.user_blocks b
    where b.blocker_id = v_user_id and b.blocked_id = p_user_id
  ) then
    return;
  end if;
  if not public.share_a_board(v_user_id, p_user_id)
     and not public.are_friends(v_user_id, p_user_id)
     and not exists (
       select 1 from public.friend_requests r
       where (r.sender_id = v_user_id and r.receiver_id = p_user_id)
          or (r.sender_id = p_user_id and r.receiver_id = v_user_id)
     ) then
    raise exception 'user_unavailable' using errcode = 'P0001';
  end if;

  insert into public.user_blocks (blocker_id, blocked_id)
  values (v_user_id, p_user_id);
  delete from public.friendships f
  where f.user_a = least(v_user_id, p_user_id)
    and f.user_b = greatest(v_user_id, p_user_id);
  -- A no stays on record: blocking and unblocking does not shorten it.
  update public.friend_requests r
  set closed_at = now()
  where r.closed_at is null
    and (
      (r.sender_id = v_user_id and r.receiver_id = p_user_id)
      or (r.sender_id = p_user_id and r.receiver_id = v_user_id)
    );
end;
$$;

-- Lets somebody be asked and matched again. They are not friends again.
create or replace function public.unblock_user(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  delete from public.user_blocks b
  where b.blocker_id = v_user_id and b.blocked_id = p_user_id;
end;
$$;

-- Everything on the friends screen:
--
--   friends    [person]
--   received   [person + id], requests the caller can answer
--   sent       [{id, user_id, username}], requests that are open to the caller
--   blocked    [{user_id, username, display_name}]
--
-- A person has user_id, username, display_name and the fields of an avatar.
create or replace function public.my_friends()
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
    'friends', coalesce((
      select jsonb_agg(
        public.person_json(p) order by lower(p.display_name), p.username
      )
      from public.profiles p
      where p.id in (
        select f.user_b from public.friendships f where f.user_a = v_user_id
        union all
        select f.user_a from public.friendships f where f.user_b = v_user_id
      )
    ), '[]'::jsonb),
    'received', coalesce((
      select jsonb_agg(
        public.person_json(p) || jsonb_build_object('id', r.id)
        order by r.created_at desc, r.id
      )
      from public.friend_requests r
      join public.profiles p on p.id = r.sender_id
      where r.receiver_id = v_user_id
        and r.closed_at is null
        and r.declined_at is null
    ), '[]'::jsonb),
    'sent', coalesce((
      select jsonb_agg(
        jsonb_build_object('id', r.id, 'user_id', p.id, 'username', p.username)
        order by r.created_at desc, r.id
      )
      from public.friend_requests r
      join public.profiles p on p.id = r.receiver_id
      where r.sender_id = v_user_id and r.closed_at is null
    ), '[]'::jsonb),
    'blocked', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'user_id', p.id,
          'username', p.username,
          'display_name', p.display_name
        )
        order by b.created_at desc, p.username
      )
      from public.user_blocks b
      join public.profiles p on p.id = b.blocked_id
      where b.blocker_id = v_user_id
    ), '[]'::jsonb)
  );
end;
$$;

revoke execute on function public.request_friend_by_username(text) from public, anon;
revoke execute on function public.request_friend(uuid) from public, anon;
revoke execute on function public.answer_friend_request(uuid, boolean) from public, anon;
revoke execute on function public.cancel_friend_request(uuid) from public, anon;
revoke execute on function public.remove_friend(uuid) from public, anon;
revoke execute on function public.block_user(uuid) from public, anon;
revoke execute on function public.unblock_user(uuid) from public, anon;
revoke execute on function public.my_friends() from public, anon;
grant execute on function public.request_friend_by_username(text) to authenticated;
grant execute on function public.request_friend(uuid) to authenticated;
grant execute on function public.answer_friend_request(uuid, boolean) to authenticated;
grant execute on function public.cancel_friend_request(uuid) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.block_user(uuid) to authenticated;
grant execute on function public.unblock_user(uuid) to authenticated;
grant execute on function public.my_friends() to authenticated;

-- ---------------------------------------------------------------------------
-- What changes elsewhere
-- ---------------------------------------------------------------------------

-- As in *_achievements_rewards.sql, and friends can see it, too.
create or replace function public.get_profile_showcase(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_user_id is distinct from v_user_id
     and not public.share_a_board(v_user_id, p_user_id)
     and not public.are_friends(v_user_id, p_user_id) then
    raise exception 'showcase_not_visible' using errcode = 'P0001';
  end if;

  return public.level_json(p_user_id) || (
    select jsonb_build_object(
      'frame', p.equipped_frame,
      'title', p.equipped_title,
      'achievements', coalesce((
        select jsonb_agg(
          jsonb_build_object(
            'id', a.id,
            'title_ar', a.title_ar,
            'title_en', a.title_en,
            'description_ar', a.description_ar,
            'description_en', a.description_en,
            'icon', a.icon
          )
          order by picked.place
        )
        from unnest(p.showcase) with ordinality as picked (id, place)
        join public.achievements a on a.id = picked.id
      ), '[]'::jsonb)
    )
    from public.profiles p
    where p.id = p_user_id
  );
end;
$$;

revoke execute on function public.get_profile_showcase(uuid) from public, anon;
grant execute on function public.get_profile_showcase(uuid) to authenticated;

-- True when a member of the board blocked the user, or the other way round.
create or replace function public.board_has_blocked(p_board_id uuid, p_user_id uuid)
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
      and public.is_blocked_pair(p_user_id, m.user_id)
  );
$$;

revoke execute on function public.board_has_blocked(uuid, uuid) from public, anon, authenticated;

-- As in *_challenge_rounds.sql, without boards that have somebody who blocked the
-- caller, or whom the caller blocked. Their codes still work.
create or replace function public.quick_match(p_challenges boolean default false)
returns public.boards
language plpgsql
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
      and not public.board_has_blocked(b.id, v_user_id)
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
        and not public.board_has_blocked(b.id, v_user_id)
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

    -- Somebody may have joined it while this waited for the lock.
    if public.board_has_blocked(v_board.id, v_user_id) then
      continue;
    end if;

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
