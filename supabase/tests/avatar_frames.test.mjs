// The names of the frames are in the database and in the texts of the app, and
// their pictures in its assets.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';

import { TestDatabase } from './harness.mjs';

const migration = '20261223120000';

const texts = (language) =>
  JSON.parse(
    readFileSync(
      new URL(`../../lib/l10n/app_${language}.arb`, import.meta.url),
      'utf8',
    ),
  );
/** frame_pencil is framePencil in the texts. */
const keyOf = (id) => id.replace(/_(\w)/g, (_, letter) => letter.toUpperCase());

const frames = (db) =>
  db.sql(`select * from public.rewards where kind = 'frame' order by position`);
const catalog = async (db) => ({
  rewards: await db.sql('select * from public.rewards order by id'),
  achievements: await db.sql('select * from public.achievements order by id'),
});
const events = (db, userId, kind, count) =>
  db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     select $1, $2, gen_random_uuid()::text, 0 from generate_series(1, $3)`,
    [userId, kind, count],
  );
const older = async (t) => {
  const db = await TestDatabase.create({ before: migration });
  t.after(() => db.close());
  return db;
};
const failsUnchanged = async (db, message) => {
  const before = await catalog(db);
  await assert.rejects(db.migrate(), message);
  assert.deepEqual(await catalog(db), before);
};

test('frames have the same names in the database and in the app, and a picture each', async (t) => {
  const db = await TestDatabase.create();
  t.after(() => db.close());
  const [ar, en] = [texts('ar'), texts('en')];
  const rows = await frames(db);
  assert.equal(rows.length, 11);
  assert.deepEqual(
    rows.map((r) => [r.id, r.name_ar, r.name_en]),
    rows.map((r) => [r.id, ar[keyOf(r.id)], en[keyOf(r.id)]]),
  );
  for (const field of ['name_ar', 'name_en']) {
    assert.equal(new Set(rows.map((r) => r[field])).size, 11, field);
  }
  assert.deepEqual(
    readdirSync(new URL('../../assets/frames/', import.meta.url)).sort(),
    rows.map((r) => `${r.id}.svg`).sort(),
  );
});

test('only the names, the two new frames and their achievements change', async (t) => {
  const db = await older(t);
  const before = await catalog(db);
  await db.migrate({ before: '20261223120001' });
  const after = await catalog(db);

  const added = ['frame_night', 'frame_roses'];
  const nameless = (rows) =>
    rows.map(({ name_ar, name_en, ...rest }) =>
      rest.kind === 'frame' ? rest : { name_ar, name_en, ...rest },
    );
  assert.deepEqual(
    nameless(after.rewards.filter((r) => !added.includes(r.id))),
    nameless(before.rewards),
  );
  assert.deepEqual(
    after.rewards.filter((r) => added.includes(r.id)).map((r) => [r.id, r.kind, r.unlock_level]),
    added.map((id) => [id, 'frame', null]),
  );
  const linked = { reactions_10: 'frame_night', photos_5: 'frame_roses' };
  assert.deepEqual(
    after.achievements,
    before.achievements.map((a) => ({ ...a, reward_id: linked[a.id] ?? a.reward_id })),
  );
  assert.deepEqual((await frames(db)).slice(-2).map((r) => r.id), added);
});

test('who has the achievement already has the frame, and a worn one stays on', async (t) => {
  const db = await older(t);
  const [sara, omar] = [await db.signUp('sara'), await db.signUp('omar')];
  await events(db, sara, 'reaction_received', 10);
  await events(db, sara, 'photo_added', 5);
  await events(db, sara, 'board_finished', 10);
  await events(db, omar, 'reaction_received', 9);
  await db.call(sara, 'equip_reward', 'frame', 'frame_petals');
  const unlocked = () =>
    db.sql('select * from public.user_achievements order by user_id, achievement_id');
  const before = await unlocked();
  await db.migrate();
  assert.deepEqual(await unlocked(), before);

  const mine = await db.call(sara, 'my_progress');
  assert.equal(mine.frame, 'frame_petals');
  const of = (progress, id) => progress.rewards.find((r) => r.id === id);
  assert.deepEqual(
    ['frame_night', 'frame_roses'].map((id) => {
      const { unlocked, achievement_id } = of(mine, id);
      return [unlocked, achievement_id];
    }),
    [[true, 'reactions_10'], [true, 'photos_5']],
  );
  for (const id of ['frame_night', 'frame_roses']) {
    await db.call(sara, 'equip_reward', 'frame', id);
    assert.equal((await db.call(sara, 'my_progress')).frame, id);
  }

  // The others unlock it like any other.
  const wear = () => db.call(omar, 'equip_reward', 'frame', 'frame_night');
  await assert.rejects(wear(), /reward_locked/);
  await events(db, omar, 'reaction_received', 1);
  await wear();
  await assert.rejects(
    db.call(omar, 'equip_reward', 'frame', 'frame_roses'),
    /reward_locked/,
  );
});

test('it fails and changes nothing when a frame is missing', async (t) => {
  const db = await older(t);
  await db.sql(`delete from public.rewards where id = 'frame_dots'`);
  await failsUnchanged(db, /expected 9 frames in public\.rewards, found 8/);
});

for (const id of ['reactions_10', 'photos_5']) {
  const expected = /expected reactions_10 and photos_5 without a reward .* found 1/;

  test(`it fails and changes nothing when ${id} is missing`, async (t) => {
    const db = await older(t);
    await db.sql('delete from public.achievements where id = $1', [id]);
    await failsUnchanged(db, expected);
  });

  test(`it fails and changes nothing when ${id} has a reward`, async (t) => {
    const db = await older(t);
    await db.sql(
      `insert into public.rewards (position, id, kind, name_ar, name_en)
       values (99, 'title_extra', 'title', 'x', 'x')`,
    );
    await db.sql(
      `update public.achievements set reward_id = 'title_extra' where id = $1`,
      [id],
    );
    await failsUnchanged(db, expected);
  });
}
