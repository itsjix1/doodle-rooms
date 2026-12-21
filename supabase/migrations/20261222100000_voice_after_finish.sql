-- Voice for a while after a board is finished.
--
-- Members who finish a board together are still in its room, looking at the
-- result, and the app keeps their voice on. Someone who loses the
-- connection then needs a new token, which voice_access() refused for every
-- closed board. It now also gives tokens for a board that its members
-- finished less than voice_after_finish() ago. Expired and inactive boards
-- are still refused, and everything else is checked as before.
--
-- Errors (SQLSTATE P0001, code as the message):
--
--   not_authenticated     no signed-in user
--   profile_required      the user has no profile yet
--   not_a_member          no such board, or the user is not a member of it
--   board_closed          the board expired, is inactive, or was finished
--                         longer than voice_after_finish() ago
--   voice_not_available   the board is public (voice is for private boards)
--   rate_limited          more than voice_token_limit() tokens in a minute

-- How long members can still join voice after finishing a board.
create or replace function public.voice_after_finish()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '1 hour';
$$;

revoke execute on function public.voice_after_finish() from public, anon, authenticated;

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

  if not public.board_is_live(v_board.status, v_board.last_activity_at)
     and not coalesce(
       v_board.status = 'finished'
         and v_board.finished_at > now() - public.voice_after_finish(),
       false
     ) then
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
