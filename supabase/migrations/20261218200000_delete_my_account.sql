-- In-app account deletion.
--
-- delete_my_account() deletes the caller's auth user and profile. What
-- happens to everything that referenced them:
--
--   boards they own        ownership goes to another member (below), so the
--                          board does not disappear for the others
--   boards with nobody     deleted with their strokes: once the last member
--     else on them         is gone nobody could ever open them again
--   memberships            deleted (cascade); handle_board_member_removed()
--                          promotes the next admin where one is needed
--   finish votes           deleted with the membership; the majority is
--                          checked again, like when a member leaves
--   strokes                stay on shared boards with author_id null
--   voice token requests   deleted (cascade)
--   sessions, identities   deleted (cascade in the auth schema)
--
-- The new owner is the remaining admin who joined first or, when no admin
-- remains, the member who joined first. The second case picks the same
-- member handle_board_member_removed() promotes, so the owner of a board
-- is always one of its admins.
--
-- Errors (SQLSTATE P0001, code as the message):
--
--   not_authenticated   no signed-in user, or the account no longer exists
--                       (so a retry after a lost response gets this code)

create or replace function public.delete_my_account()
returns void
language plpgsql
volatile
security definer
set search_path = ''
-- Removing the author from a very active user's strokes can outlast the
-- default API timeout. PostgREST applies this to the whole request.
set statement_timeout = '60s'
as $$
declare
  v_user_id uuid := auth.uid();
  v_boards uuid[];
begin
  if v_user_id is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  -- One account deletion at a time. Two owners who share boards and delete
  -- their accounts together would otherwise wait for each other, or hand a
  -- board to someone who is about to be gone. Released on commit.
  perform pg_advisory_xact_lock(hashtextextended('delete_my_account', 0));

  -- Lock the user, then the profile: from here on this user cannot create
  -- or join a board, so the list below stays complete.
  perform 1 from auth.users u where u.id = v_user_id for update;
  if not found then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;
  perform 1 from public.profiles p where p.id = v_user_id for update;

  -- Every board the user is on or owns (they may have left one they own),
  -- locked so members cannot come or go while it is handed over.
  v_boards := array(
    select b.id
    from public.boards b
    where b.owner_id = v_user_id
       or exists (
         select 1 from public.board_members m
         where m.board_id = b.id and m.user_id = v_user_id
       )
    order by b.id
    for update of b
  );

  delete from public.boards b
  where b.id = any (v_boards)
    and not exists (
      select 1 from public.board_members m
      where m.board_id = b.id and m.user_id <> v_user_id
    );

  update public.boards b
  set owner_id = (
    select m.user_id
    from public.board_members m
    where m.board_id = b.id and m.user_id <> v_user_id
    order by (m.role = 'admin') desc, m.joined_at, m.user_id
    limit 1
  )
  where b.id = any (v_boards) and b.owner_id = v_user_id;

  -- Cascades to the profile and from there to everything listed above.
  delete from auth.users u where u.id = v_user_id;
end;
$$;

comment on function public.delete_my_account() is
  'Deletes the caller''s account. Shared boards are handed over, not deleted.';

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

comment on column public.boards.owner_id is
  'Handed over by delete_my_account() while other members remain; the cascade only removes boards without members.';
