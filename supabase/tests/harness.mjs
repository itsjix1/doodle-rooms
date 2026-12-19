// Runs the real migrations in PGlite (Postgres compiled to WebAssembly), so
// they can be tested without Docker or a Supabase project.
//
// The parts of Supabase the migrations rely on are stubbed: the API roles
// with their default privileges, auth.users, auth.uid(), and the realtime and
// storage schemas. PGlite has a single connection, so locking between
// concurrent users is not covered.
import { PGlite } from '@electric-sql/pglite';
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const migrationsDir = fileURLToPath(new URL('../migrations/', import.meta.url));

// pg_cron and pg_net do not exist in PGlite.
const skipped = /schedule_board_expiry|schedule_media_cleanup/;

const supabaseStub = `
  create role anon nologin;
  create role authenticated nologin;
  create role service_role nologin bypassrls;

  create schema auth;
  create table auth.users (
    id uuid primary key default gen_random_uuid(),
    email text unique,
    raw_app_meta_data jsonb not null default '{}',
    raw_user_meta_data jsonb not null default '{}'
  );
  create table auth.identities (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references auth.users (id) on delete cascade
  );
  create function auth.uid() returns uuid language sql stable as $$
    select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
  $$;

  create schema realtime;
  create table realtime.messages (
    id bigint generated always as identity primary key,
    topic text, extension text, payload jsonb
  );
  alter table realtime.messages enable row level security;
  create function realtime.topic() returns text language sql stable as $$
    select nullif(current_setting('realtime.topic', true), '')
  $$;

  -- Like the migrations of the Storage service (github.com/supabase/storage):
  -- objects do not reference auth.users and cannot be deleted with SQL.
  create schema storage;
  create table storage.buckets (
    id text primary key,
    name text not null unique,
    public boolean default false,
    file_size_limit bigint,
    allowed_mime_types text[]
  );
  create table storage.objects (
    id uuid primary key default gen_random_uuid(),
    bucket_id text references storage.buckets (id),
    name text,
    owner_id text,
    metadata jsonb,
    created_at timestamptz default now(),
    unique (bucket_id, name)
  );
  alter table storage.buckets enable row level security;
  alter table storage.objects enable row level security;
  create function storage.protect_delete() returns trigger language plpgsql as $$
  begin
    if coalesce(current_setting('storage.allow_delete_query', true), 'false') <> 'true' then
      raise exception 'Direct deletion from storage tables is not allowed. Use the Storage API instead.'
        using errcode = '42501';
    end if;
    return null;
  end;
  $$;
  create trigger protect_objects_delete before delete on storage.objects
    for each statement execute function storage.protect_delete();
  grant all on storage.buckets, storage.objects to anon, authenticated, service_role;

  grant usage on schema public, auth, realtime, storage to anon, authenticated, service_role;
  grant execute on all functions in schema auth, realtime to anon, authenticated;
  grant select, insert on realtime.messages to authenticated;
  alter default privileges in schema public
    grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public
    grant execute on functions to anon, authenticated, service_role;
`;

export const textItem = ({ payload, ...item } = {}) => ({
  id: crypto.randomUUID(),
  kind: 'text',
  x: 540,
  y: 720,
  scale: 1,
  rotation: 0,
  version: 1,
  payload: {
    text: 'أجمل يوم',
    color: '#1E1E24',
    size: 'medium',
    paper: true,
    ...payload,
  },
  ...item,
});

export const imageItem = (board, { payload, ...item } = {}, path) => {
  const id = item.id ?? crypto.randomUUID();
  return {
    kind: 'image',
    x: 540,
    y: 720,
    scale: 1,
    rotation: 0,
    version: 1,
    payload: {
      path: path ?? `${board.id}/${id}.jpg`,
      width: 1600,
      height: 1200,
      ...payload,
    },
    ...item,
    id,
  };
};

export class TestDatabase {
  #db;

  static async create() {
    const database = new TestDatabase();
    database.#db = await PGlite.create();
    await database.#db.exec(supabaseStub);
    for (const file of readdirSync(migrationsDir).sort()) {
      if (!file.endsWith('.sql') || skipped.test(file)) continue;
      await database.#db.exec(readFileSync(migrationsDir + file, 'utf8'));
    }
    return database;
  }

  close() {
    return this.#db.close();
  }

  /** Runs a query as the database owner, past RLS. */
  async sql(text, params = []) {
    return (await this.#db.query(text, params)).rows;
  }

  /** Runs a query like the API does for a signed-in user. */
  as(userId, text, params = []) {
    return this.#withRole('authenticated', userId, text, params);
  }

  /** Runs a query like the API does for a guest. */
  asGuest(text, params = []) {
    return this.#withRole('anon', '', text, params);
  }

  /** Runs a query like the API does with the secret key. */
  asService(text, params = []) {
    return this.#withRole('service_role', '', text, params);
  }

  async #withRole(role, userId, text, params, { storageApi = false } = {}) {
    return this.#db.transaction(async (tx) => {
      if (storageApi) {
        await tx.exec(`set local storage.allow_delete_query = 'true'`);
      }
      await tx.query(
        `select set_config('request.jwt.claim.sub', $1, true)`,
        [userId],
      );
      await tx.exec(`set local role ${role}`);
      return (await tx.query(text, params)).rows;
    });
  }

  /** Signs a user up with email; the trigger creates the profile. */
  async signUp(username) {
    const [user] = await this.sql(
      `insert into auth.users (email, raw_app_meta_data, raw_user_meta_data)
       values ($1, '{"provider": "email"}', $2) returning id`,
      [
        `${username}@example.com`,
        JSON.stringify({
          username,
          display_name: username,
          birth_date: '2000-01-01',
        }),
      ],
    );
    await this.sql('insert into auth.identities (user_id) values ($1)', [user.id]);
    return user.id;
  }

  async createBoard(
    userId,
    { type = 'free', maxPlayers = 4, visibility = 'private' } = {},
  ) {
    const [board] = await this.as(
      userId,
      `select * from public.create_board($1, 'Board', $2, $3)`,
      [type, maxPlayers, visibility],
    );
    return board;
  }

  // --- What the Storage API does for a signed-in user ----------------------

  /** Uploads a file without upsert; throws when a policy refuses it. */
  async upload(userId, name, { bucket = 'board-media' } = {}) {
    await this.as(
      userId,
      `insert into storage.objects (bucket_id, name, owner_id, metadata)
       values ($1, $2, $3, '{"mimetype": "image/jpeg"}')`,
      [bucket, name, userId],
    );
    return name;
  }

  /** The files of [name] the user can read (and sign URLs for). */
  readFile(userId, name) {
    return this.as(userId, 'select name from storage.objects where name = $1', [
      name,
    ]);
  }

  /** Deletes a file and returns the names that were deleted. */
  async removeFile(userId, name) {
    const rows = await this.#withRole(
      'authenticated',
      userId,
      'delete from storage.objects where name = $1 returning name',
      [name],
      { storageApi: true },
    );
    return rows.map((row) => row.name);
  }

  // --- Scrapbook items -----------------------------------------------------

  async upsertItem(userId, board, item) {
    const [row] = await this.as(
      userId,
      'select * from public.upsert_board_item($1, $2)',
      [board.id, JSON.stringify(item)],
    );
    return row;
  }

  /** Uploads a file and adds the image item for it. */
  async addImage(userId, board, overrides = {}) {
    const id = crypto.randomUUID();
    const path = await this.upload(userId, `${board.id}/${id}.jpg`);
    return this.upsertItem(userId, board, imageItem(board, { id, ...overrides }, path));
  }

  /** Joins, then moves joined_at so the join order is always distinct. */
  async join(userId, board, { order }) {
    await this.as(userId, 'select public.join_board_by_code($1)', [board.code]);
    await this.sql(
      `update public.board_members
       set joined_at = now() + make_interval(mins => $3)
       where board_id = $1 and user_id = $2`,
      [board.id, userId, order],
    );
  }

  async saveStrokes(userId, board, count, { points = [10, 10, 20, 20] } = {}) {
    const strokes = Array.from({ length: count }, () => ({
      id: crypto.randomUUID(),
      tool: 'pen',
      color: '#F07C9B',
      width: 8,
      points,
    }));
    await this.as(userId, 'select * from public.save_strokes($1, $2)', [
      board.id,
      JSON.stringify(strokes),
    ]);
    return strokes;
  }
}
