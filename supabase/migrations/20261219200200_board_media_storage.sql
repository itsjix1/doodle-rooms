-- Files of scrapbook images: the private Storage bucket "board-media".
--
-- A file is named "<board_id>/<item_id>.jpg" (or ".webp"). The app uploads it
-- first and then adds the item with upsert_board_item().
--
-- Policies on storage.objects for this bucket:
--
--   read     members of the board. Signing a URL needs this too; a signed URL
--            stops working by itself a few minutes later.
--   insert   members of a live scrapbook board, in that board's folder, while
--            can_add_board_media() allows it (see there).
--   update   nobody: a file never changes.
--   delete   whoever uploaded it, and the admins of the board.
--
-- The bucket itself refuses files over 2 MB and types other than JPEG and
-- WebP.
--
-- Files are never deleted with SQL: Storage refuses it, and it would leave
-- the file itself behind. media_cleanup_batch() only lists the files nobody
-- uses any more. The "media-cleanup" Edge Function deletes them through the
-- Storage API:
-- https://supabase.com/docs/guides/storage/management/delete-objects

-- storage.objects once had a foreign key to auth.users, which would stop
-- anyone who uploaded a photo from deleting their account. Supabase dropped
-- it; make sure before relying on it.
do $$
begin
  if exists (
    select 1
    from pg_catalog.pg_constraint c
    where c.contype = 'f'
      and c.conrelid = 'storage.objects'::regclass
      and c.confrelid = 'auth.users'::regclass
  ) then
    raise exception
      'storage.objects still references auth.users: accounts with photos could not be deleted';
  end if;
end;
$$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'board-media', 'board-media', false, 2097152,
  array['image/jpeg', 'image/webp']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- ---------------------------------------------------------------------------
-- Helpers for the policies
-- ---------------------------------------------------------------------------
-- Policies run as the connecting user, so authenticated must be able to call
-- these. They only tell callers about themselves.

-- The board of a "<board_id>/<item_id>.jpg" or ".webp" file name, or null for
-- any other name.
create or replace function public.board_id_from_media_path(p_name text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case
    when p_name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|webp)$'
      then substr(p_name, 1, 36)::uuid
    else null
  end;
$$;

create or replace function public.is_board_admin(p_board_id uuid)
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
      and m.role = 'admin'
  );
$$;

-- Whether the caller may upload the file p_name: a well-formed name in the
-- folder of a live scrapbook board they are a member of, for an item that was
-- not deleted, while the board has room. Room means:
--
--   - fewer than 20 images, counting files whose item is not there yet;
--   - fewer than 60 files in all. Files of deleted images can stay until the
--     next cleanup, and adding and deleting images in a loop must not fill
--     the bucket.
--
-- Uploads at the same moment can each see the last free place.
-- upsert_board_item() counts again under a lock, so a board never gets more
-- than 20 images, and the cleanup removes the file that came too late.
create or replace function public.can_add_board_media(p_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_board_id uuid := public.board_id_from_media_path(p_name);
  v_images integer;
  v_waiting integer;
  v_files integer;
begin
  if v_board_id is null or not exists (
    select 1
    from public.boards b
    join public.board_members m on m.board_id = b.id
    where b.id = v_board_id
      and b.type = 'scrapbook'
      and public.board_is_live(b.status, b.last_activity_at)
      and m.user_id = (select auth.uid())
  ) then
    return false;
  end if;
  if exists (
    select 1
    from public.board_item_deletions d
    where d.item_id = substr(p_name, 38, 36)::uuid
  ) then
    return false;
  end if;

  select count(*) into v_images
  from public.board_items i
  where i.board_id = v_board_id and i.kind = 'image';

  select
    count(*),
    count(*) filter (
      where not exists (
        select 1 from public.board_items i
        where i.kind = 'image' and i.payload ->> 'path' = o.name
      )
      and not exists (
        select 1 from public.board_item_deletions d where d.path = o.name
      )
    )
  into v_files, v_waiting
  from storage.objects o
  where o.bucket_id = 'board-media'
    -- Every name that starts with "<board_id>/" ('0' comes right after '/').
    and o.name collate "C" >= v_board_id::text || '/'
    and o.name collate "C" < v_board_id::text || '0';

  return v_images + v_waiting < public.board_image_limit()
     and v_files < 3 * public.board_image_limit();
end;
$$;

revoke execute on function public.board_id_from_media_path(text) from public, anon;
revoke execute on function public.is_board_admin(uuid) from public, anon;
revoke execute on function public.can_add_board_media(text) from public, anon;
grant execute on function public.board_id_from_media_path(text) to authenticated;
grant execute on function public.is_board_admin(uuid) to authenticated;
grant execute on function public.can_add_board_media(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Policies
-- ---------------------------------------------------------------------------

create policy "Board members can read board media"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'board-media'
    and public.is_board_member(public.board_id_from_media_path(name))
  );

create policy "Board members can add board media"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'board-media'
    and public.can_add_board_media(name)
  );

create policy "Uploaders and admins can delete board media"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'board-media'
    and (
      owner_id = (select auth.uid())::text
      or public.is_board_admin(public.board_id_from_media_path(name))
    )
  );

-- ---------------------------------------------------------------------------
-- Cleanup
-- ---------------------------------------------------------------------------

-- Names of files in the bucket that belong to no item, oldest first. A file
-- whose item was deleted is listed at once. Any other one only after an hour:
-- its upload may have finished a moment ago, with the item about to follow.
--
-- It looks at what is there instead of keeping a queue, so nothing is lost
-- when a run fails: the file is listed again next time.
create or replace function public.media_cleanup_batch(p_limit integer default 500)
returns setof text
language sql
stable
security definer
set search_path = ''
as $$
  select o.name
  from storage.objects o
  where o.bucket_id = 'board-media'
    and not exists (
      select 1 from public.board_items i
      where i.kind = 'image' and i.payload ->> 'path' = o.name
    )
    and (
      o.created_at < now() - interval '1 hour'
      or exists (
        select 1 from public.board_item_deletions d where d.path = o.name
      )
    )
  order by o.created_at, o.name
  -- The Storage API deletes at most 1000 files per call.
  limit least(greatest(coalesce(p_limit, 500), 1), 1000);
$$;

comment on function public.media_cleanup_batch(integer) is
  'Files in "board-media" that no item uses. For the media-cleanup Edge Function only.';

revoke execute on function public.media_cleanup_batch(integer) from public, anon, authenticated;
grant execute on function public.media_cleanup_batch(integer) to service_role;

notify pgrst, 'reload schema';
