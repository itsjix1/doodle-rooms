-- Scrapbook boards: images and text notes above the drawing.
--
-- create_board() now accepts the type 'scrapbook' (always private, as the
-- boards_scrapbook_private constraint already requires). 'challenge' is still
-- type_not_available. Everything else about boards is the same for them:
-- members, codes, voice, inactivity and finish votes.
--
-- An item has its centre (x, y) in logical canvas units (1080 x 1440, like
-- strokes), a scale, a rotation in radians and a stacking order z. Its
-- payload depends on the kind:
--
--   image  { "path": "<board_id>/<item_id>.jpg" or ".webp",
--            "width": 1 to 1600, "height": 1 to 1600 }       (pixels)
--   text   { "text": 1 to 200 characters, "color": "#RRGGBB",
--            "size": "small" | "medium" | "large", "paper": true | false }
--
-- Item ids are made by the client, so a retry after a lost response never
-- creates an item twice. Clients read with get_board_items() and write with
-- upsert_board_item(), reorder_board_item() and delete_board_item().
--
-- Last write wins. The server owns the version and raises it by one with
-- every change. A client sends the version it knows plus one. A write older
-- than what is stored is ignored, and the stored item is returned instead.
--
-- Who may do what on a live board: every member adds items, moves, scales and
-- turns them, and changes their order. Only the author changes the text of a
-- note. The author and the board's admins delete.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   items_not_available   the board is not a scrapbook
--   invalid_item          the item is malformed (see above)
--   board_item_limit      the board already has 100 items
--   board_image_limit     the board already has 20 images
--   item_id_conflict      the id is used on another board
--   item_deleted          the item was deleted; it does not come back
--   item_not_found        no such item on this board (reorder only)
--   not_item_author       only the author (or, to delete, an admin) may
--   media_missing         the caller did not upload the image file
--
-- and, as before: not_authenticated, profile_required, not_a_member,
-- board_closed.

-- ---------------------------------------------------------------------------
-- Limits
-- ---------------------------------------------------------------------------

create or replace function public.board_item_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 100;
$$;

create or replace function public.board_image_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 20;
$$;

revoke execute on function public.board_item_limit() from public, anon, authenticated;
revoke execute on function public.board_image_limit() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Validation
-- ---------------------------------------------------------------------------

-- The CASE guards keep each step from running on input it would fail on.
create or replace function public.board_item_payload_valid(
  p_kind text,
  p_board_id uuid,
  p_item_id uuid,
  p_payload jsonb
)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(case
    when p_payload is null or jsonb_typeof(p_payload) <> 'object' then false
    when p_kind = 'text' then
      p_payload - array['text', 'color', 'size', 'paper'] = '{}'::jsonb
      and jsonb_typeof(p_payload -> 'text') = 'string'
      and char_length(p_payload ->> 'text') between 1 and 200
      and p_payload ->> 'text' ~ '[^[:space:]]'
      -- Line breaks are the only control characters allowed.
      and replace(p_payload ->> 'text', E'\n', '') !~ '[[:cntrl:]]'
      and jsonb_typeof(p_payload -> 'color') = 'string'
      and p_payload ->> 'color' ~ '^#[0-9A-F]{6}$'
      and p_payload ->> 'size' in ('small', 'medium', 'large')
      and jsonb_typeof(p_payload -> 'paper') = 'boolean'
    when p_kind = 'image' then
      p_payload - array['path', 'width', 'height'] = '{}'::jsonb
      and p_payload ->> 'path' in (
        p_board_id::text || '/' || p_item_id::text || '.jpg',
        p_board_id::text || '/' || p_item_id::text || '.webp'
      )
      and case
        when jsonb_typeof(p_payload -> 'width') is distinct from 'number'
          or jsonb_typeof(p_payload -> 'height') is distinct from 'number'
          then false
        else (p_payload ->> 'width')::numeric between 1 and 1600
          and (p_payload ->> 'width')::numeric % 1 = 0
          and (p_payload ->> 'height')::numeric between 1 and 1600
          and (p_payload ->> 'height')::numeric % 1 = 0
      end
    else false
  end, false);
$$;

-- True when p_item is an item as the client sends it:
--   { "id": uuid, "kind": "image" | "text", "x", "y", "scale", "rotation",
--     "version": integer, "payload": {...} }
create or replace function public.board_item_json_valid(
  p_board_id uuid,
  p_item jsonb
)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(case
    when p_board_id is null then false
    when p_item is null or jsonb_typeof(p_item) <> 'object' then false
    when coalesce(p_item ->> 'id', '')
      !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then false
    when exists (
      select 1
      from unnest(array['x', 'y', 'scale', 'rotation', 'version']) as f (name)
      where jsonb_typeof(p_item -> f.name) is distinct from 'number'
    ) then false
    else (p_item ->> 'x')::numeric between 0 and 1080
      and (p_item ->> 'y')::numeric between 0 and 1440
      and (p_item ->> 'scale')::numeric between 0.1 and 10
      and (p_item ->> 'rotation')::numeric between -3.1416 and 3.1416
      and (p_item ->> 'version')::numeric between 1 and 2000000000
      and (p_item ->> 'version')::numeric % 1 = 0
      and public.board_item_payload_valid(
        p_item ->> 'kind', p_board_id, (p_item ->> 'id')::uuid,
        p_item -> 'payload'
      )
  end, false);
$$;

revoke execute on function public.board_item_payload_valid(text, uuid, uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.board_item_json_valid(uuid, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.board_items (
  -- Generated by the client (see the top of this file).
  id uuid primary key,
  board_id uuid not null references public.boards (id) on delete cascade,
  -- Text notes stay when their author deletes their account, like strokes.
  -- Images go with their author (see below).
  author_id uuid references public.profiles (id) on delete set null,
  kind text not null,
  x double precision not null,
  y double precision not null,
  scale double precision not null,
  rotation double precision not null,
  z integer not null,
  payload jsonb not null,
  version integer not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint board_items_kind_check check (kind in ('image', 'text')),
  constraint board_items_image_author_check
    check (kind <> 'image' or author_id is not null),
  constraint board_items_x_range check (x between 0 and 1080),
  constraint board_items_y_range check (y between 0 and 1440),
  constraint board_items_scale_range check (scale between 0.1 and 10),
  constraint board_items_rotation_range
    check (rotation between -3.1416 and 3.1416),
  constraint board_items_version_positive check (version >= 1),
  constraint board_items_payload_check
    check (public.board_item_payload_valid(kind, board_id, id, payload))
);

comment on table public.board_items is
  'Images and text notes of scrapbook boards. Read by members, written through the item functions only.';

create index board_items_board_idx on public.board_items (board_id, z);
create index board_items_author_idx on public.board_items (author_id);
-- Which files are in use (media cleanup).
create unique index board_items_path_idx
  on public.board_items ((payload ->> 'path'))
  where kind = 'image';

-- Deleted items, whatever deleted them: a member, the board or an account.
-- Kept for a day: a late save from another device must not bring an item
-- back, and media_cleanup_batch() lists the files named here without waiting.
-- No foreign key, since the board may be gone too.
create table public.board_item_deletions (
  item_id uuid primary key,
  -- File in the "board-media" bucket; null for text notes.
  path text,
  deleted_at timestamptz not null default now()
);

comment on table public.board_item_deletions is
  'Recently deleted board items and the files they leave behind. Internal.';

create index board_item_deletions_path_idx
  on public.board_item_deletions (path)
  where path is not null;

create or replace function public.handle_board_item_deleted()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.board_item_deletions (item_id, path)
  values (old.id, old.payload ->> 'path')
  on conflict (item_id) do update
    set path = excluded.path, deleted_at = excluded.deleted_at;
  return null;
end;
$$;

revoke execute on function public.handle_board_item_deleted() from public, anon, authenticated;

create trigger board_items_after_delete
  after delete on public.board_items
  for each row
  execute function public.handle_board_item_deleted();

-- Photos are personal, so they never outlive their author's account. A
-- trigger, so that this also holds for accounts deleted from the dashboard.
create or replace function public.handle_profile_images_removed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.board_items i
  where i.author_id = old.id and i.kind = 'image';
  return old;
end;
$$;

revoke execute on function public.handle_profile_images_removed() from public, anon, authenticated;

create trigger profiles_remove_images
  before delete on public.profiles
  for each row
  execute function public.handle_profile_images_removed();

-- ---------------------------------------------------------------------------
-- Row level security and privileges
-- ---------------------------------------------------------------------------

alter table public.board_items enable row level security;
revoke all on table public.board_items from anon, authenticated;
grant select on table public.board_items to authenticated;

create policy "Members can view the items of their boards"
  on public.board_items
  for select
  to authenticated
  using (public.is_board_member(board_id));

-- No insert, update or delete policies: every change goes through the
-- functions below.

-- Internal: no policies, only security definer functions use it.
alter table public.board_item_deletions enable row level security;
revoke all on table public.board_item_deletions from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Writing
-- ---------------------------------------------------------------------------

-- Locks the board and checks that the caller may change items on it. Returns
-- the caller's role.
create or replace function public.lock_board_for_items(
  p_board_id uuid,
  p_user_id uuid
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_board public.boards;
  v_role text;
begin
  -- One change at a time per board, so the limits and z are counted right.
  -- No key update: inserting items only needs a key share lock.
  select b.* into v_board
  from public.boards b
  where b.id = p_board_id
  for no key update;

  select m.role into v_role
  from public.board_members m
  where m.board_id = p_board_id and m.user_id = p_user_id;

  -- The same error for a missing board and someone else's board.
  if v_role is null then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  if v_board.type <> 'scrapbook' then
    raise exception 'items_not_available' using errcode = 'P0001';
  end if;
  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;
  return v_role;
end;
$$;

revoke execute on function public.lock_board_for_items(uuid, uuid) from public, anon, authenticated;

-- Adds an item (on top of the others) or changes one, and returns it as
-- stored. An image can only be added after the caller uploaded its file.
create or replace function public.upsert_board_item(
  p_board_id uuid,
  p_item jsonb
)
returns public.board_items
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_item public.board_items;
  v_id uuid;
  v_kind text := p_item ->> 'kind';
  v_payload jsonb := p_item -> 'payload';
  v_x double precision;
  v_y double precision;
  v_scale double precision;
  v_rotation double precision;
begin
  if not public.board_item_json_valid(p_board_id, p_item) then
    raise exception 'invalid_item' using errcode = 'P0001';
  end if;
  v_id := (p_item ->> 'id')::uuid;
  v_x := (p_item ->> 'x')::double precision;
  v_y := (p_item ->> 'y')::double precision;
  v_scale := (p_item ->> 'scale')::double precision;
  v_rotation := (p_item ->> 'rotation')::double precision;

  perform public.lock_board_for_items(p_board_id, v_user_id);

  select i.* into v_item from public.board_items i where i.id = v_id;

  if found then
    if v_item.board_id <> p_board_id then
      raise exception 'item_id_conflict' using errcode = 'P0001';
    end if;
    if v_item.kind <> v_kind then
      raise exception 'invalid_item' using errcode = 'P0001';
    end if;
    -- Written without knowing the latest changes, or a repeated request.
    if (p_item ->> 'version')::integer < v_item.version
       or (v_item.x, v_item.y, v_item.scale, v_item.rotation, v_item.payload)
          = (v_x, v_y, v_scale, v_rotation, v_payload) then
      return v_item;
    end if;
    if v_item.payload <> v_payload then
      -- An image keeps its file.
      if v_kind = 'image' then
        raise exception 'invalid_item' using errcode = 'P0001';
      end if;
      if v_item.author_id is distinct from v_user_id then
        raise exception 'not_item_author' using errcode = 'P0001';
      end if;
    end if;

    update public.board_items i
    set x = v_x, y = v_y, scale = v_scale, rotation = v_rotation,
        payload = v_payload, version = i.version + 1, updated_at = now()
    where i.id = v_id
    returning i.* into v_item;
  else
    if exists (
      select 1 from public.board_item_deletions d where d.item_id = v_id
    ) then
      raise exception 'item_deleted' using errcode = 'P0001';
    end if;
    if (
      select count(*) from public.board_items i where i.board_id = p_board_id
    ) >= public.board_item_limit() then
      raise exception 'board_item_limit' using errcode = 'P0001';
    end if;
    if v_kind = 'image' then
      if (
        select count(*)
        from public.board_items i
        where i.board_id = p_board_id and i.kind = 'image'
      ) >= public.board_image_limit() then
        raise exception 'board_image_limit' using errcode = 'P0001';
      end if;
      if not exists (
        select 1
        from storage.objects o
        where o.bucket_id = 'board-media'
          and o.name = v_payload ->> 'path'
          and o.owner_id = v_user_id::text
      ) then
        raise exception 'media_missing' using errcode = 'P0001';
      end if;
    end if;

    insert into public.board_items (
      id, board_id, author_id, kind, x, y, scale, rotation, z, payload
    )
    values (
      v_id, p_board_id, v_user_id, v_kind, v_x, v_y, v_scale, v_rotation,
      (
        select coalesce(max(i.z), 0) + 1
        from public.board_items i
        where i.board_id = p_board_id
      ),
      v_payload
    )
    returning * into v_item;
  end if;

  update public.boards set last_activity_at = now() where id = p_board_id;
  return v_item;
end;
$$;

revoke execute on function public.upsert_board_item(uuid, jsonb) from public, anon;
grant execute on function public.upsert_board_item(uuid, jsonb) to authenticated;

-- Moves an item above ('front') or below ('back') every other one and returns
-- it. An item that is already there does not change.
create or replace function public.reorder_board_item(
  p_board_id uuid,
  p_item_id uuid,
  p_to text
)
returns public.board_items
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_item public.board_items;
  v_min integer;
  v_max integer;
begin
  if p_to is null or p_to not in ('front', 'back') then
    raise exception 'invalid_item' using errcode = 'P0001';
  end if;
  perform public.lock_board_for_items(p_board_id, v_user_id);

  select i.* into v_item
  from public.board_items i
  where i.id = p_item_id and i.board_id = p_board_id;
  if not found then
    raise exception 'item_not_found' using errcode = 'P0001';
  end if;

  select min(i.z), max(i.z) into v_min, v_max
  from public.board_items i
  where i.board_id = p_board_id and i.id <> p_item_id;
  if v_min is null
     or (p_to = 'front' and v_item.z > v_max)
     or (p_to = 'back' and v_item.z < v_min) then
    return v_item;
  end if;

  update public.board_items i
  set z = case p_to when 'front' then v_max + 1 else v_min - 1 end,
      version = i.version + 1,
      updated_at = now()
  where i.id = p_item_id
  returning i.* into v_item;

  update public.boards set last_activity_at = now() where id = p_board_id;
  return v_item;
end;
$$;

revoke execute on function public.reorder_board_item(uuid, uuid, text) from public, anon;
grant execute on function public.reorder_board_item(uuid, uuid, text) to authenticated;

-- Deletes an item: its author, or an admin of the board. Returns false when
-- it is already gone, so a retry is not an error. The app removes the file of
-- an image right away; the media cleanup catches the ones it could not.
create or replace function public.delete_board_item(
  p_board_id uuid,
  p_item_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_role text;
  v_author_id uuid;
begin
  v_role := public.lock_board_for_items(p_board_id, v_user_id);

  select i.author_id into v_author_id
  from public.board_items i
  where i.id = p_item_id and i.board_id = p_board_id;
  if not found then
    return false;
  end if;
  if v_role <> 'admin' and v_author_id is distinct from v_user_id then
    raise exception 'not_item_author' using errcode = 'P0001';
  end if;

  delete from public.board_items i where i.id = p_item_id;
  update public.boards set last_activity_at = now() where id = p_board_id;
  return true;
end;
$$;

revoke execute on function public.delete_board_item(uuid, uuid) from public, anon;
grant execute on function public.delete_board_item(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- Every item of a board from back to front (at most 100, so no pages).
-- Members can read the items of closed boards too.
create or replace function public.get_board_items(p_board_id uuid)
returns setof public.board_items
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
  select i.*
  from public.board_items i
  where i.board_id = p_board_id
  order by i.z, i.id;
end;
$$;

revoke execute on function public.get_board_items(uuid) from public, anon;
grant execute on function public.get_board_items(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- create_board: scrapbook boards can be created
-- ---------------------------------------------------------------------------
-- Only the type check changed since *_create_boards.sql.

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
  -- Challenge boards come in a later release.
  if p_type = 'challenge' then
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
-- Housekeeping
-- ---------------------------------------------------------------------------

-- Run every hour by the "expire-inactive-boards" job. It now also forgets
-- item deletions older than a day. Still returns how many boards it expired.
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

  return v_count;
end;
$$;

revoke execute on function public.expire_inactive_boards() from public, anon, authenticated;

notify pgrst, 'reload schema';
