-- Realtime Authorization for the live board channels.
--
-- Every board has one private Realtime channel with the topic
-- "board:<board_id>". Clients join it with `private: true`, and Realtime
-- then checks the policies below on realtime.messages:
--
--   - select: may the user receive broadcast and presence on the topic
--     (checked when joining);
--   - insert: may the user send broadcast and track presence on it.
--
-- Both allow members of that board only, through is_board_member(). Any
-- other topic, a malformed one, or a board the user is not a member of is
-- denied. Members of finished boards still pass (the vote that finishes a
-- board is announced on the channel right after), but the app does not
-- join the channel of a closed board.
--
-- Realtime caches the result for the connection, so a member who leaves or
-- is removed can keep receiving until their next join. The app therefore
-- also ignores messages from users that are not current members.
--
-- Dashboard: Realtime > Settings > "Allow public access" can be turned off
-- so only private channels can be joined at all (the app uses no public
-- channels).

-- The board id of a "board:<uuid>" topic, or null for any other topic.
create or replace function public.board_id_from_topic(p_topic text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case
    when p_topic ~ '^board:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then substr(p_topic, 7)::uuid
    else null
  end;
$$;

-- Evaluated by the policies as the connecting user. It only parses text.
revoke execute on function public.board_id_from_topic(text) from public, anon;
grant execute on function public.board_id_from_topic(text) to authenticated;

drop policy if exists "Board members can receive board messages"
  on realtime.messages;
drop policy if exists "Board members can send board messages"
  on realtime.messages;

create policy "Board members can receive board messages"
  on realtime.messages
  for select
  to authenticated
  using (
    realtime.messages.extension in ('broadcast', 'presence')
    and public.is_board_member(
      public.board_id_from_topic((select realtime.topic()))
    )
  );

create policy "Board members can send board messages"
  on realtime.messages
  for insert
  to authenticated
  with check (
    realtime.messages.extension in ('broadcast', 'presence')
    and public.is_board_member(
      public.board_id_from_topic((select realtime.topic()))
    )
  );
