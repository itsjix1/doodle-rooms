// The names of the titles are in the database and in the texts of the app.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { TestDatabase } from './harness.mjs';

const renaming = '20261222230400';

const texts = (language) =>
  JSON.parse(
    readFileSync(
      new URL(`../../lib/l10n/app_${language}.arb`, import.meta.url),
      'utf8',
    ),
  );
/** title_company is titleCompany in the texts. */
const keyOf = (id) => id.replace(/_(\w)/g, (_, letter) => letter.toUpperCase());

const titles = (db) =>
  db.sql(`select * from public.rewards where kind = 'title' order by position`);

test('titles have the same names in the database and in the app', async (t) => {
  const db = await TestDatabase.create();
  t.after(() => db.close());
  const [ar, en] = [texts('ar'), texts('en')];
  const rows = await titles(db);
  assert.equal(rows.length, 9);
  assert.deepEqual(
    rows.map((r) => [r.id, r.name_ar, r.name_en]),
    rows.map((r) => [r.id, ar[keyOf(r.id)], en[keyOf(r.id)]]),
  );
  for (const field of ['name_ar', 'name_en']) {
    assert.equal(new Set(rows.map((r) => r[field])).size, 9, field);
  }
});

test('renaming changes names only, and a worn title stays on', async (t) => {
  const db = await TestDatabase.create({ before: renaming });
  t.after(() => db.close());
  const [sara, omar] = [await db.signUp('sara'), await db.signUp('omar')];
  await db.finishedBoard(sara, omar);
  await db.as(sara, `select public.equip_reward('title', 'title_company')`);

  const catalog = async () => ({
    rewards: await db.sql(
      `select id, kind, unlock_level, position from public.rewards order by id`,
    ),
    others: await db.sql(
      `select * from public.rewards where kind <> 'title' order by id`,
    ),
    achievements: await db.sql('select * from public.achievements order by id'),
    unlocked: await db.sql(
      'select * from public.user_achievements order by user_id, achievement_id',
    ),
  });
  const before = await catalog();
  const names = await titles(db);
  // Later migrations change other rewards.
  await db.migrate({ before: '20261223' });
  assert.deepEqual(await catalog(), before);

  const renamed = (await titles(db)).filter(
    (r, i) => r.name_ar !== names[i].name_ar || r.name_en !== names[i].name_en,
  );
  assert.deepEqual(renamed.map((r) => r.id), [
    'title_company', 'title_star', 'title_colours', 'title_gallery',
    'title_team', 'title_ink', 'title_weeks',
  ]);
  const mine = await db.call(sara, 'my_progress');
  assert.equal(mine.title, 'title_company');
  const worn = mine.rewards.find((r) => r.id === 'title_company');
  assert.deepEqual([worn.unlocked, worn.name_en], [true, 'First Spark']);
});

test('renaming fails and changes nothing when a title is missing', async (t) => {
  const db = await TestDatabase.create({ before: renaming });
  t.after(() => db.close());
  await db.sql(`delete from public.rewards where id = 'title_margins'`);
  const before = await titles(db);
  await assert.rejects(db.migrate(), /expected 9 titles in public\.rewards, found 8/);
  assert.deepEqual(await titles(db), before);
});
