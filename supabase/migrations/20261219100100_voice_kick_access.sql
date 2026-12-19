-- Dropping a removed member from voice, checked by the "voice-token" Edge
-- Function (action "kick").
--
-- LiveKit knows nothing about board members, so a removed member stays in
-- the voice room until someone takes them out. After remove_member(), the
-- admin's app asks the function to do it. The function calls
-- voice_kick_access() with the admin's own JWT, so auth.uid() is the caller,
-- and only contacts LiveKit when it returns. Errors (SQLSTATE P0001, code as
-- the message):
--
--   not_authenticated   no signed-in user
--   profile_required    the user has no profile yet
--   not_a_member        no such board, or the caller is not a member of it
--   not_admin           the caller is not an admin of the board
--   still_a_member      the target is on the board: remove them first
--   rate_limited        more than voice_token_limit() requests in a minute
--
-- Kicks and voice tokens share one per-user budget, and as with
-- voice_access() only successful requests count towards it. A closed board
-- does not refuse: a member removed at the last moment must still go.

create or replace function public.voice_kick_access(
  p_board_id uuid,
  p_user_id uuid
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_role text;
  v_recent integer;
begin
  select m.role into v_role
  from public.board_members m
  where m.board_id = p_board_id and m.user_id = v_user_id;

  -- A board the caller is not in reads as missing: no hint that it exists.
  if v_role is null then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  if v_role <> 'admin' then
    raise exception 'not_admin' using errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.board_members m
    where m.board_id = p_board_id and m.user_id = p_user_id
  ) then
    raise exception 'still_a_member' using errcode = 'P0001';
  end if;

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
end;
$$;

revoke execute on function public.voice_kick_access(uuid, uuid) from public, anon;
grant execute on function public.voice_kick_access(uuid, uuid) to authenticated;
