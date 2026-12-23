// Runs the real migrations in PGlite (Postgres compiled to WebAssembly), so
// they can be tested without Docker or a Supabase project.
//
// The parts of Supabase the migrations rely on are stubbed: the API roles
// with their default privileges, auth.users, auth.uid(), and the realtime and
// storage schemas. PGlite has a single connection, so locking between
// concurrent users is not covered.
import { PGlite } from '@electric-sql/pglite';
import { fuzzystrmatch } from '@electric-sql/pglite/contrib/fuzzystrmatch';
import { pg_trgm } from '@electric-sql/pglite/contrib/pg_trgm';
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

  create schema extensions;
  grant usage on schema extensions to anon, authenticated, service_role;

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

export const penStrokes = (count, points = [10, 10, 20, 20]) =>
  Array.from({ length: count }, () => ({
    id: crypto.randomUUID(),
    tool: 'pen',
    color: '#F07C9B',
    width: 8,
    points,
  }));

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
  #pending = [];

  /**
   * With every migration applied; or only those before [before] (the start of
   * a file name), to fill the database like an older version did. The others
   * follow with migrate().
   */
  static async create({ before } = {}) {
    const database = new TestDatabase();
    database.#db = await PGlite.create({
      extensions: { fuzzystrmatch, pg_trgm },
    });
    await database.#db.exec(supabaseStub);
    database.#pending = readdirSync(migrationsDir)
      .filter((file) => file.endsWith('.sql') && !skipped.test(file))
      .sort();
    await database.migrate({ before });
    return database;
  }

  async migrate({ before } = {}) {
    while (this.#pending.length > 0) {
      if (before && this.#pending[0] >= before) return;
      const file = this.#pending.shift();
      await this.#db.exec(readFileSync(migrationsDir + file, 'utf8'));
    }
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

  // --- Challenge boards ----------------------------------------------------

  async createChallenge(
    userId,
    { mode = 'team', minutes = 10, maxPlayers = 4, visibility = 'private' } = {},
  ) {
    const [board] = await this.as(
      userId,
      `select * from public.create_board('challenge', 'Board', $1, $2, $3, $4)`,
      [maxPlayers, visibility, mode, minutes],
    );
    return board;
  }

  /** Calls a function that answers with the challenge state (as jsonb). */
  async challenge(userId, name, ...params) {
    const list = params.map((_, i) => `$${i + 1}`).join(', ');
    const [row] = await this.as(
      userId,
      `select public.${name}(${list}) as state`,
      params,
    );
    return row.state;
  }

  /** The current round as [userId] reads it. */
  async round(userId, board) {
    return (await this.challenge(userId, 'get_challenge_state', board.id)).round;
  }

  /** Moves a round so that it has [seconds] left (negative: ended before). */
  async setRemaining(round, seconds) {
    await this.sql(
      `update public.challenge_rounds
       set started_at = now() + make_interval(secs => $2) - (ends_at - started_at),
           ends_at = now() + make_interval(secs => $2)
       where id = $1`,
      [round.id, seconds],
    );
  }

  /** Saves [count] new strokes in a round and returns them. */
  async saveRoundStrokes(userId, round, count = 1) {
    const strokes = penStrokes(count);
    await this.as(userId, 'select * from public.save_round_strokes($1, $2)', [
      round.id,
      JSON.stringify(strokes),
    ]);
    return strokes;
  }

  roundStrokes(userId, round, after = 0, limit = 1000) {
    return this.as(userId, 'select * from public.get_round_strokes($1, $2, $3)', [
      round.id,
      after,
      limit,
    ]);
  }

  // --- Community -----------------------------------------------------------

  /** A free board with a stroke of every member, finished. */
  async finishedBoard(...users) {
    const board = await this.createBoard(users[0]);
    for (const [i, user] of users.slice(1).entries()) {
      await this.join(user, board, { order: i + 1 });
    }
    for (const user of users) await this.saveStrokes(user, board, 1);
    await this.finish(board);
    return board;
  }

  async finish(board) {
    await this.sql(
      `update public.boards set status = 'finished', finished_at = now()
       where id = $1`,
      [board.id],
    );
  }

  /** Publishes a work and returns the id of the post. */
  async publish(userId, board, { round, drawing, showName = false, event = null, title = null } = {}) {
    const [row] = await this.as(
      userId,
      // Without an event and a title the call of older apps, also for older
      // databases.
      `select public.publish_work($1, $2, $3, $4${event || title !== null ? ', $5::date' : ''}${title !== null ? ', $6' : ''}) as id`,
      [
        board.id, round?.id ?? null, drawing?.id ?? null, showName,
        ...(event || title !== null ? [event] : []),
        ...(title !== null ? [title] : []),
      ],
    );
    return row.id;
  }

  /** A page of a feed; [userId] null for a guest. */
  async feed(userId, feed = 'newest', { limit = 10, before } = {}) {
    const text = 'select public.get_community_feed($1, $2, $3, $4, $5) as posts';
    const params = [
      feed,
      limit,
      before?.created_at ?? null,
      before?.id ?? null,
      before?.reaction_count ?? null,
    ];
    const [row] = userId
      ? await this.as(userId, text, params)
      : await this.asGuest(text, params);
    return row.posts;
  }

  report(userId, postId, reason = 'spam') {
    return this.as(userId, 'select public.report_post($1, $2)', [postId, reason]);
  }

  // --- Friends --------------------------------------------------------------

  /** Calls a function with [params] and returns its (single) answer. */
  async call(userId, name, ...params) {
    const list = params.map((_, i) => `$${i + 1}`).join(', ');
    const text = `select public.${name}(${list}) as answer`;
    const [row] = userId
      ? await this.as(userId, text, params)
      : await this.asGuest(text, params);
    return row.answer;
  }

  friendsOf(userId) {
    return this.call(userId, 'my_friends');
  }

  /** Two users who are friends, without a request. */
  async befriend(a, b) {
    await this.sql('select public.add_friendship($1, $2)', [a, b]);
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
    const strokes = penStrokes(count, points);
    await this.as(userId, 'select * from public.save_strokes($1, $2)', [
      board.id,
      JSON.stringify(strokes),
    ]);
    return strokes;
  }
}
