-- Finding people by their name.
--
-- Until now a request needed the exact username or a shared board. Now people
-- can be searched for by username or display name, if they agreed to it:
-- profiles.discoverable is null until they were asked, and only true counts as a
-- yes. Nothing else is said about them: no suggestions, no online status.
--
-- What search_users() finds, never the caller or somebody blocked, either way:
--
--   * People who agreed, by any part of their names and by similar spellings.
--   * Friends, and whoever has an open request to the caller, the same way: the
--     caller sees their names anyway.
--   * Anybody else only by their exact username, and then only that username
--     comes back. This is what a request by username told before.
--
-- Searching sends nothing to anybody. A request that was declined looks like one
-- that was sent (see *_friends.sql).
--
-- Of a search only its time is kept, for the limits, and for about a day.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   too_many_searches      60 searches within a minute or 600 within 24 hours;
--                          the error detail is the seconds to wait
--   invalid_discoverable   neither yes nor no
--
-- and, as before: not_authenticated, profile_required.

create extension if not exists pg_trgm with schema extensions;
create extension if not exists fuzzystrmatch with schema extensions;

-- ---------------------------------------------------------------------------
-- Who can be found
-- ---------------------------------------------------------------------------

-- Not writable for users: their update privilege names other columns only.
alter table public.profiles
  add column discoverable boolean;

comment on column public.profiles.discoverable is
  'Whether others find this user by searching their name. Null: not asked yet, like no.';

create or replace function public.set_discoverable(p_discoverable boolean)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_discoverable is null then
    raise exception 'invalid_discoverable' using errcode = 'P0001';
  end if;

  update public.profiles p
  set discoverable = p_discoverable
  where p.id = v_user_id;
end;
$$;

revoke execute on function public.set_discoverable(boolean) from public, anon;
grant execute on function public.set_discoverable(boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- How names are compared
-- ---------------------------------------------------------------------------

-- A name without what does not matter when searching: case, extra spaces, and in
-- Arabic the tashkeel, the tatweel and the variants of alef, taa marbuta and
-- alef maqsura. The indexes below are built with it: after a change of this
-- function they have to be built again.
create or replace function public.search_text(p_text text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select btrim(regexp_replace(
    translate(
      regexp_replace(
        -- Composed, so that an alef with a separate hamza is one letter.
        lower(normalize(p_text, NFC)),
        '[\u0610-\u061A\u0640\u064B-\u065F\u0670]', '', 'g'
      ),
      'أإآٱةى',
      'ااااهي'
    ),
    '\s+', ' ', 'g'
  ));
$$;

-- An index calls it with the privileges of whoever changes the row, and users
-- change their display name directly. It only transforms its argument.
revoke execute on function public.search_text(text) from public, anon;
grant execute on function public.search_text(text) to authenticated;

create index profiles_username_search_idx
  on public.profiles using gin (username extensions.gin_trgm_ops);
create index profiles_display_name_search_idx
  on public.profiles
  using gin (public.search_text(display_name) extensions.gin_trgm_ops);

-- True when a name is spelled almost like the text searched for. Both went
-- through search_text(). In short names one other letter already leaves few
-- trigrams in common, so the letters that differ are counted, too: for the whole
-- name and for each of its words.
create or replace function public.is_spelled_like(p_name text, p_query text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select char_length(p_query) >= 3 and (
    extensions.similarity(p_name, p_query) >= 0.3
    or exists (
      select 1
      from unnest(p_name || string_to_array(p_name, ' ')) as part (word),
           (select case when char_length(p_query) <= 5 then 1 else 2 end) as allowed (edits)
      where extensions.levenshtein_less_equal(part.word, p_query, allowed.edits)
        <= allowed.edits
    )
  );
$$;

revoke execute on function public.is_spelled_like(text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Limits
-- ---------------------------------------------------------------------------

create or replace function public.friend_searches_per_minute()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 60;
$$;

create or replace function public.friend_searches_per_day()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 600;
$$;

revoke execute on function public.friend_searches_per_minute() from public, anon, authenticated;
revoke execute on function public.friend_searches_per_day() from public, anon, authenticated;

create table public.friend_searches (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  searched_at timestamptz not null default now()
);

comment on table public.friend_searches is
  'When users searched for people, for the limits. What was typed is not kept.';

create index friend_searches_user_idx
  on public.friend_searches (user_id, searched_at);

-- No policies: only security definer functions use this table.
alter table public.friend_searches enable row level security;
revoke all on table public.friend_searches from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The search
-- ---------------------------------------------------------------------------

-- At most 10 people whose names match, the best first:
--
--   1. this username
--   2. usernames that start with the text
--   3. display names that start with it, or have a word that does
--   4. names that contain it
--   5. names that are spelled almost like it
--
-- and within each the most similar, then the shortest, then by the alphabet.
--
-- Each has "username", "limited" and "state" (none, sent, received or friend;
-- received also has "request_id"). Unless "limited" is true they have
-- the other fields of person_json(), too.
--
-- The text has 2 to 40 characters, without spaces around it and an "@" in front.
-- Others find nobody, and do not count for the limits.
create or replace function public.search_users(p_query text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_typed text := btrim(regexp_replace(p_query, '\s+', ' ', 'g'));
  v_query text;
  v_pattern text;
  v_known uuid[];
  v_free_at timestamptz;
begin
  v_typed := btrim(regexp_replace(v_typed, '^@', ''));
  if v_typed is null or char_length(v_typed) not between 2 and 40 then
    return '[]'::jsonb;
  end if;
  -- Marks alone leave nothing to search for.
  v_query := public.search_text(v_typed);
  if char_length(v_query) < 2 then
    return '[]'::jsonb;
  end if;

  -- One search of a user at a time, so that all of them are counted.
  perform public.lock_user_pair(v_user_id, null);
  select greatest(
    case
      when count(*) filter (where s.searched_at > now() - interval '1 minute')
        >= public.friend_searches_per_minute()
      then min(s.searched_at) filter (where s.searched_at > now() - interval '1 minute')
        + interval '1 minute'
    end,
    case
      when count(*) >= public.friend_searches_per_day()
      then min(s.searched_at) + interval '24 hours'
    end
  ) into v_free_at
  from public.friend_searches s
  where s.user_id = v_user_id
    and s.searched_at > now() - interval '24 hours';
  if v_free_at is not null then
    raise exception 'too_many_searches' using
      errcode = 'P0001',
      detail = greatest(1, ceil(extract(epoch from v_free_at - now())))::integer::text;
  end if;
  insert into public.friend_searches (user_id) values (v_user_id);

  -- An underscore is a letter of usernames, not a placeholder.
  v_pattern := regexp_replace(v_query, '([\\%_])', '\\\1', 'g');

  -- Whose names the caller sees anyway.
  v_known := array(
    select f.user_b from public.friendships f where f.user_a = v_user_id
    union all
    select f.user_a from public.friendships f where f.user_b = v_user_id
    union all
    select r.sender_id from public.friend_requests r
    where r.receiver_id = v_user_id
      and r.closed_at is null
      and r.declined_at is null
  );

  return (
    with direct as materialized (
      select
        p.id,
        case
          when p.username = v_query then 1
          when p.username like v_pattern || '%' then 2
          when ' ' || public.search_text(p.display_name) like '% ' || v_pattern || '%' then 3
          else 4
        end as tier
      from public.profiles p
      where (
          p.username like '%' || v_pattern || '%'
          or public.search_text(p.display_name) like '%' || v_pattern || '%'
        )
        and (
          p.discoverable
          or p.id = any (v_known)
          or p.username = v_query
        )
        and p.id <> v_user_id
        and not public.is_blocked_pair(v_user_id, p.id)
    ),
    -- Reads every profile that can be found, so only when there is room left.
    similar_names as (
      select p.id, 5 as tier
      from public.profiles p
      where (select count(*) from direct) < 10
        and (p.discoverable or p.id = any (v_known))
        and (
          public.is_spelled_like(p.username, v_query)
          or public.is_spelled_like(public.search_text(p.display_name), v_query)
        )
        and p.id <> v_user_id
        and not exists (select 1 from direct d where d.id = p.id)
        and not public.is_blocked_pair(v_user_id, p.id)
    ),
    best as (
      select
        found.id,
        row_number() over (
          order by
            found.tier,
            greatest(
              extensions.similarity(p.username, v_query),
              extensions.similarity(public.search_text(p.display_name), v_query)
            ) desc,
            char_length(p.username),
            p.username collate "C"
        ) as place
      from (select * from direct union all select * from similar_names) as found
      join public.profiles p on p.id = found.id
      order by place
      limit 10
    )
    select coalesce(jsonb_agg(
      case
        when p.discoverable or p.id = any (v_known)
        then public.person_json(p) || jsonb_build_object('limited', false)
        else jsonb_build_object('username', p.username, 'limited', true)
      end
      || case
        when public.are_friends(v_user_id, p.id)
        then jsonb_build_object('state', 'friend')
        when received.id is not null
        then jsonb_build_object('state', 'received', 'request_id', received.id)
        -- Also when it was declined: the sender is not told.
        when exists (
          select 1 from public.friend_requests r
          where r.sender_id = v_user_id
            and r.receiver_id = p.id
            and r.closed_at is null
        )
        then jsonb_build_object('state', 'sent')
        else jsonb_build_object('state', 'none')
      end
      order by best.place
    ), '[]'::jsonb)
    from best
    join public.profiles p on p.id = best.id
    left join public.friend_requests received
      on received.sender_id = p.id
      and received.receiver_id = v_user_id
      and received.closed_at is null
      and received.declined_at is null
  );
end;
$$;

revoke execute on function public.search_users(text) from public, anon;
grant execute on function public.search_users(text) to authenticated;

-- ---------------------------------------------------------------------------
-- What changes elsewhere
-- ---------------------------------------------------------------------------

-- As in *_board_invites.sql, plus the times of searches.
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

  delete from public.friend_searches
  where searched_at < now() - interval '1 day';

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

revoke execute on function public.expire_inactive_boards() from public, anon, authenticated;

notify pgrst, 'reload schema';
