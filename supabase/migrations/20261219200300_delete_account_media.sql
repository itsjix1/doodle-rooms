-- Account deletion with scrapbook images.
--
-- What is new since *_delete_my_account.sql (the rest is unchanged):
--
--   images       deleted from shared boards too. Deleting an item records its
--                file in board_item_deletions, so media_cleanup_batch() lists
--                it at once and the next hourly media cleanup deletes it.
--   text notes   stay on shared boards with author_id null, like strokes.
--
-- The files themselves cannot be deleted here: Storage refuses SQL deletes
-- (see *_board_media_storage.sql).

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

  -- The boards are locked, so no image can be added in between.
  delete from public.board_items i
  where i.author_id = v_user_id and i.kind = 'image';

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

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
