// Runs the real migrations in PGlite (Postgres compiled to WebAssembly), so
// they can be tested without Docker or a Supabase project.
//
// The parts of Supabase the migrations rely on are stubbed: the API roles
// with their default privileges, auth.users, auth.uid() and the realtime
// schema. PGlite has a single connection, so locking between concurrent
// users is not covered.
import { PGlite } from '@electric-sql/pglite';
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const migrationsDir = fileURLToPath(new URL('../migrations/', import.meta.url));

// pg_cron does not exist in PGlite.
const skipped = /schedule_board_expiry/;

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

  grant usage on schema public, auth, realtime to anon, authenticated, service_role;
  grant execute on all functions in schema auth, realtime to anon, authenticated;
  grant select, insert on realtime.messages to authenticated;
  alter default privileges in schema public
    grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public
    grant execute on functions to anon, authenticated, service_role;
`;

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

  async #withRole(role, userId, text, params) {
    return this.#db.transaction(async (tx) => {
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

  async createBoard(userId, { maxPlayers = 4, visibility = 'private' } = {}) {
    const [board] = await this.as(
      userId,
      `select * from public.create_board('free', 'Board', $1, $2)`,
      [maxPlayers, visibility],
    );
    return board;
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
