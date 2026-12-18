-- Voice chat access, checked by the "voice-token" Edge Function.
--
-- The function calls voice_access() with the user's own JWT, so auth.uid()
-- is the caller. It answers whether that user may talk in a board's voice
-- room, and with which name and colour, and counts the request against a
-- small per-user rate limit. Errors (SQLSTATE P0001, code as the message):
--
--   not_authenticated     no signed-in user
--   profile_required      the user has no profile yet
--   not_a_member          no such board, or the user is not a member of it
--   board_closed          the board is finished, expired or inactive
--   voice_not_available   the board is public (voice is for private boards)
--   rate_limited          more than voice_token_limit() tokens in a minute
--
-- Only successful requests count towards the limit.

create table public.voice_token_requests (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  requested_at timestamptz not null default now()
);

comment on table public.voice_token_requests is
  'Recent voice token requests, for the per-user rate limit. Internal.';

create index voice_token_requests_user_idx
  on public.voice_token_requests (user_id, requested_at);

-- Internal: no policies, and only voice_access() (security definer) uses it.
alter table public.voice_token_requests enable row level security;
revoke all on table public.voice_token_requests from public, anon, authenticated;

-- Voice tokens one user may get per minute.
create or replace function public.voice_token_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 20;
$$;

revoke execute on function public.voice_token_limit() from public, anon, authenticated;

-- The caller's display name and avatar colour for the voice room of
-- p_board_id, after checking they may join it (see the codes above).
create or replace function public.voice_access(p_board_id uuid)
returns table (display_name text, avatar_color text)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards%rowtype;
  v_recent integer;
begin
  select b.* into v_board
  from public.boards b
  where b.id = p_board_id;

  -- A board the user is not in reads as missing: no hint that it exists.
  if not found or not exists (
    select 1
    from public.board_members m
    where m.board_id = p_board_id
      and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;

  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;

  if v_board.visibility <> 'private' then
    raise exception 'voice_not_available' using errcode = 'P0001';
  end if;

  -- Rate limit: forget this user's requests older than a minute, then
  -- count the rest.
  delete from public.voice_token_requests r
  where r.user_id = v_user_id
    and r.requested_at < now() - interval '1 minute';

  select count(*) into v_recent
  from public.voice_token_requests r
  where r.user_id = v_user_id;

  if v_recent >= public.voice_token_limit() then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;

  insert into public.voice_token_requests (user_id) values (v_user_id);

  return query
  select p.display_name, p.avatar_color
  from public.profiles p
  where p.id = v_user_id;
end;
$$;

revoke execute on function public.voice_access(uuid) from public, anon;
grant execute on function public.voice_access(uuid) to authenticated;
