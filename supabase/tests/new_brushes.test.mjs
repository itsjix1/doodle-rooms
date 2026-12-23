// The names of the brushes are in the database and in the texts of the app.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

const migration = '20261223130000';
const old = ['brush_dashes', 'brush_beads', 'brush_ribbon', 'brush_twin'];
const added = ['brush_dip', 'brush_pencil', 'brush_dip_soft', 'brush_spray'];

const texts = (language) =>
  JSON.parse(
    readFileSync(
      new URL(`../../lib/l10n/app_${language}.arb`, import.meta.url),
      'utf8',
    ),
  );
/** brush_dip_soft is brushDipSoft in the texts. */
const keyOf = (id) => id.replace(/_(\w)/g, (_, letter) => letter.toUpperCase());

const brushes = (db) =>
  db.sql(`select * from public.rewards where kind = 'brush' order by position`);
const contents = async (db) => ({
  rewards: await db.sql('select * from public.rewards order by id'),
  achievements: await db.sql('select * from public.achievements order by id'),
  strokes: await db.sql('select * from public.board_strokes order by seq'),
});
const older = async (t) => {
  const db = await TestDatabase.create({ before: migration });
  t.after(() => db.close());
  return db;
};
const giveXp = (db, userId, amount) =>
  db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     values ($1, 'board_finished', gen_random_uuid()::text, $2)`,
    [userId, amount],
  );
const playRounds = (db, userId, count) =>
  db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     select $1, 'challenge_round', gen_random_uuid()::text, 0 from generate_series(1, $2)`,
    [userId, count],
  );
const save = (db, userId, board, brush) =>
  db.as(userId, 'select * from public.save_strokes($1, $2)', [
    board.id,
    JSON.stringify([{ ...penStrokes(1)[0], brush }]),
  ]);

test('brushes have the same names in the database and in the app', async (t) => {
  const db = await TestDatabase.create();
  t.after(() => db.close());
  const [ar, en] = [texts('ar'), texts('en')];
  const rows = await brushes(db);
  assert.deepEqual(
    rows.map((r) => [r.id, r.unlock_level, r.name_ar, r.name_en]),
    [
      ['brush_dip', 2],
      ['brush_pencil', 5],
      ['brush_dip_soft', null],
      ['brush_spray', 8],
      ['brush_stars', 12],
    ].map(([id, level]) => [id, level, ar[keyOf(id)], en[keyOf(id)]]),
  );
});

test('only the four brushes and the reward of rounds_10 change', async (t) => {
  const db = await older(t);
  const before = await contents(db);
  await db.migrate({ before: '20261223130001' });
  const after = await contents(db);
  assert.deepEqual(
    after.rewards.filter((r) => !added.includes(r.id)),
    before.rewards.filter((r) => !old.includes(r.id)),
  );
  assert.deepEqual(
    after.achievements,
    before.achievements.map((a) =>
      a.id === 'rounds_10' ? { ...a, reward_id: 'brush_dip_soft' } : a,
    ),
  );
});

test('who had unlocked an old brush has the one in its place', async (t) => {
  const db = await older(t);
  const [sara, omar] = [await db.signUp('sara'), await db.signUp('omar')];
  await giveXp(db, sara, 400);
  await playRounds(db, omar, 10);
  await db.migrate();
  const unlocked = async (userId) =>
    (await db.call(userId, 'my_progress')).rewards
      .filter((r) => r.kind === 'brush' && r.unlocked)
      .map((r) => r.id);
  assert.deepEqual(await unlocked(sara), ['brush_dip', 'brush_pencil']);
  assert.deepEqual(await unlocked(omar), ['brush_dip_soft']);

  const board = await db.createBoard(omar);
  await save(db, omar, board, 'brush_dip_soft');
  await assert.rejects(save(db, omar, board, 'brush_dip'), /brush_locked/);
  await assert.rejects(save(db, omar, board, 'brush_ribbon'), /brush_locked/);
});

test('a stroke that names an old brush becomes a plain line', async (t) => {
  const db = await older(t);
  const sara = await db.signUp('sara');
  await giveXp(db, sara, 100000);
  await playRounds(db, sara, 10);
  const board = await db.createBoard(sara);
  for (const brush of [...old, 'brush_stars', null]) {
    await save(db, sara, board, brush);
  }
  const before = await contents(db);
  await db.migrate({ before: '20261223130001' });
  assert.deepEqual(
    (await contents(db)).strokes,
    before.strokes.map((s) => ({
      ...s,
      brush: s.brush === 'brush_stars' ? s.brush : null,
    })),
  );
});

for (const [name, change, message] of [
  [
    'an old brush is missing',
    `delete from public.rewards where id = 'brush_twin'`,
    /expected 4 old brushes in public\.rewards, found 3/,
  ],
  [
    'rounds_10 is missing',
    `delete from public.achievements where id = 'rounds_10'`,
    /expected rounds_10 with the reward brush_ribbon .* found 0/,
  ],
  [
    'rounds_10 has another reward',
    `update public.achievements set reward_id = null where id = 'rounds_10'`,
    /expected rounds_10 with the reward brush_ribbon .* found 0/,
  ],
  [
    'a new brush is there already',
    `insert into public.rewards (position, id, kind, name_ar, name_en)
     values (99, 'brush_spray', 'brush', 'x', 'x')`,
    /duplicate key/,
  ],
]) {
  test(`it fails and changes nothing when ${name}`, async (t) => {
    const db = await older(t);
    await db.sql(change);
    const before = await contents(db);
    await assert.rejects(db.migrate(), message);
    assert.deepEqual(await contents(db), before);
  });
}
