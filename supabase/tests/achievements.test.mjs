import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`winner_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const progress = async (userId) =>
  (await db.as(userId, 'select public.my_progress() as mine'))[0].mine;
const showcase = async (viewer, userId) =>
  (await db.as(viewer, 'select public.get_profile_showcase($1) as p', [userId]))[0].p;
const equip = (userId, kind, id) =>
  db.as(userId, 'select public.equip_reward($1, $2)', [kind, id]);
const pick = (userId, ids) =>
  db.as(userId, 'select public.set_showcase($1)', [ids]);
const seen = (userId, level, ids = []) =>
  db.as(userId, 'select public.mark_progress_seen($1, $2)', [level, ids]);

/** Past events of a user, as the triggers record them, spread over days. */
const events = (userId, kind, count) =>
  db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     select $1, $2, gen_random_uuid()::text, 0 from generate_series(1, $3)`,
    [userId, kind, count],
  );
const giveXp = (userId, amount) =>
  db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     values ($1, 'board_finished', gen_random_uuid()::text, $2)`,
    [userId, amount],
  );
const unlockedIds = (mine) =>
  mine.achievements.filter((a) => a.unlocked_at !== null).map((a) => a.id);

// --- The catalogs -----------------------------------------------------------

test('every achievement and reward has both languages and a way to unlock it', async () => {
  const mine = await progress(await newUser());
  assert.equal(mine.achievements.length, 19);
  for (const a of mine.achievements) {
    for (const field of ['title_ar', 'title_en', 'description_ar', 'description_en', 'icon']) {
      assert.ok(a[field].length > 0, `${a.id} ${field}`);
    }
    assert.equal(a.unlocked_at, null);
    assert.equal(a.new, false);
  }
  assert.deepEqual(
    ['frame', 'title', 'brush'].map((k) => mine.rewards.filter((r) => r.kind === k).length),
    [11, 9, 5],
  );
  for (const r of mine.rewards) {
    assert.ok((r.unlock_level === null) !== (r.achievement_id === null), r.id);
    assert.equal(r.unlocked, false, r.id);
  }
});

// --- Unlocking --------------------------------------------------------------

test('an achievement is unlocked by the event that reaches it', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  await db.finishedBoard(sara, omar);
  const mine = await progress(sara);
  assert.deepEqual(unlockedIds(mine), ['boards_1']);
  assert.equal(mine.xp, 40);
  assert.equal(mine.level, 1);
  assert.equal(mine.level_xp, 0);
  assert.equal(mine.next_level_xp, 50);
  const ten = mine.achievements.find((a) => a.id === 'boards_10');
  assert.equal(ten.progress, 1);
  assert.equal(ten.threshold, 10);
  // What it unlocks can be worn.
  assert.equal(mine.rewards.find((r) => r.id === 'title_company').unlocked, true);
});

test('each kind of event unlocks its own', async () => {
  for (const [kind, count, ids] of [
    ['board_finished', 30, ['boards_1', 'boards_10', 'boards_30']],
    ['challenge_round', 30, ['rounds_1', 'rounds_10', 'rounds_30']],
    ['badge_received', 15, ['badges_1', 'badges_15']],
    ['post_published', 5, ['posts_1', 'posts_5']],
    ['reaction_received', 100, ['reactions_10', 'reactions_100']],
    ['photo_added', 25, ['photos_5', 'photos_25']],
    ['event_joined', 15, ['events_1', 'events_5', 'events_15']],
  ]) {
    const sara = await newUser();
    await events(sara, kind, count - 1);
    assert.deepEqual(unlockedIds(await progress(sara)), ids.slice(0, -1), kind);
    await events(sara, kind, 1);
    assert.deepEqual(unlockedIds(await progress(sara)), ids, kind);
  }
});

test('levels unlock achievements and rewards', async () => {
  const sara = await newUser();
  await giveXp(sara, 399);
  let mine = await progress(sara);
  assert.equal(mine.level, 4);
  assert.ok(!unlockedIds(mine).includes('level_5'));
  assert.equal(mine.rewards.find((r) => r.id === 'brush_beads').unlocked, false);
  await giveXp(sara, 1);
  mine = await progress(sara);
  assert.equal(mine.level, 5);
  assert.ok(unlockedIds(mine).includes('level_5'));
  assert.equal(mine.rewards.find((r) => r.id === 'brush_beads').unlocked, true);
});

// --- Telling the user once --------------------------------------------------

test('a level and achievements are new until one device showed them', async () => {
  const sara = await newUser();
  await giveXp(sara, 50);
  let mine = await progress(sara);
  assert.equal(mine.new_level, 2);
  assert.equal(mine.achievements.find((a) => a.id === 'boards_1').new, true);

  // A level that is still to come is not marked.
  await seen(sara, 99, ['boards_1', 'boards_10', 'nonsense']);
  mine = await progress(sara);
  assert.equal(mine.new_level, null);
  assert.equal(mine.achievements.find((a) => a.id === 'boards_1').new, false);
  await giveXp(sara, 91);
  assert.equal((await progress(sara)).new_level, 3);

  // An older device does not take it back.
  await seen(sara, 3);
  await seen(sara, 2);
  await seen(sara, null);
  assert.equal((await progress(sara)).new_level, null);
});

test('nobody marks those of someone else', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  await giveXp(sara, 50);
  await giveXp(omar, 50);
  await seen(omar, 2, ['boards_1']);
  const mine = await progress(sara);
  assert.equal(mine.new_level, 2);
  assert.equal(mine.achievements.find((a) => a.id === 'boards_1').new, true);
});

// --- Equipping --------------------------------------------------------------

test('only what is unlocked can be worn', async () => {
  const sara = await newUser();
  await fails(equip(sara, 'frame', 'frame_pencil'), 'reward_locked');
  await fails(equip(sara, 'title', 'title_company'), 'reward_locked');
  await giveXp(sara, 400);
  await equip(sara, 'frame', 'frame_pencil');
  await equip(sara, 'title', 'title_company');
  let mine = await progress(sara);
  assert.equal(mine.frame, 'frame_pencil');
  assert.equal(mine.title, 'title_company');

  // One of each: another one takes its place.
  await equip(sara, 'title', 'title_margins');
  await equip(sara, 'frame', null);
  mine = await progress(sara);
  assert.equal(mine.frame, null);
  assert.equal(mine.title, 'title_margins');
});

test('only frames and titles, as what they are', async () => {
  const sara = await newUser();
  await giveXp(sara, 10000);
  await fails(equip(sara, 'brush', 'brush_dashes'), 'invalid_reward_kind');
  await fails(equip(sara, null, 'frame_pencil'), 'invalid_reward_kind');
  await fails(equip(sara, 'frame', 'title_margins'), 'reward_not_found');
  await fails(equip(sara, 'frame', 'frame_nonsense'), 'reward_not_found');
});

test('nobody equips someone else, and columns cannot be written directly', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  await giveXp(sara, 400);
  await equip(sara, 'frame', 'frame_pencil');
  assert.equal((await progress(omar)).frame, null);
  // There is no way to name another user, and none past the function.
  await assert.rejects(
    db.as(omar, 'select public.equip_reward($1, $2, $3)', [sara, 'frame', null]),
    { code: '42883' },
  );
  for (const change of [
    `equipped_frame = 'frame_aurora'`,
    `equipped_title = 'title_ink'`,
    `showcase = '{level_10}'`,
    'level_seen = 1',
  ]) {
    await refused(db.as(sara, `update public.profiles set ${change} where id = '${sara}'`));
    await refused(db.as(omar, `update public.profiles set ${change} where id = '${sara}'`));
  }
  assert.equal((await progress(sara)).frame, 'frame_pencil');
});

// --- The showcase -----------------------------------------------------------

test('up to three unlocked achievements, in the order they were picked', async () => {
  const sara = await newUser();
  await giveXp(sara, 1350);
  await events(sara, 'post_published', 1);
  await pick(sara, ['level_10', 'boards_1', 'level_10', 'posts_1']);
  assert.deepEqual((await progress(sara)).showcase, ['level_10', 'boards_1', 'posts_1']);
  await fails(pick(sara, ['boards_1', 'level_5', 'level_10', 'posts_1']), 'showcase_limit');
  await fails(pick(sara, ['boards_30']), 'achievement_locked');
  await fails(pick(sara, ['nonsense']), 'achievement_locked');
  await fails(pick(sara, [null]), 'achievement_locked');
  assert.deepEqual((await progress(sara)).showcase, ['level_10', 'boards_1', 'posts_1']);
  await pick(sara, []);
  assert.deepEqual((await progress(sara)).showcase, []);
});

test('it is for the user and those who share a board with them', async () => {
  const [sara, omar, stranger] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(omar);
  await db.join(sara, board, { order: 1 });
  await giveXp(sara, 400);
  await equip(sara, 'title', 'title_margins');
  await pick(sara, ['level_5']);

  const shown = await showcase(omar, sara);
  assert.deepEqual(Object.keys(shown).sort(), [
    'achievements', 'frame', 'level', 'level_xp', 'next_level_xp', 'title', 'xp',
  ]);
  assert.equal(shown.level, 5);
  assert.equal(shown.title, 'title_margins');
  assert.deepEqual(shown.achievements.map((a) => a.id), ['level_5']);
  assert.deepEqual(await showcase(sara, sara), shown);

  await fails(showcase(stranger, sara), 'showcase_not_visible');
  await fails(showcase(omar, crypto.randomUUID()), 'showcase_not_visible');
  await fails(showcase(omar, null), 'showcase_not_visible');
  await db.as(sara, 'select public.leave_board($1)', [board.id]);
  await fails(showcase(omar, sara), 'showcase_not_visible');

  // Friends need no board in common.
  await db.befriend(omar, sara);
  assert.deepEqual(await showcase(omar, sara), shown);
  await db.call(sara, 'remove_friend', omar);
  await fails(showcase(omar, sara), 'showcase_not_visible');
});

// --- Next to avatars ----------------------------------------------------------

test('members of a board see frames and titles', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  const board = await db.createBoard(omar);
  await db.join(sara, board, { order: 1 });
  await giveXp(sara, 400);
  await equip(sara, 'frame', 'frame_pencil');
  await equip(sara, 'title', 'title_margins');
  const rows = await db.as(omar, 'select * from public.get_board_members($1)', [board.id]);
  const worn = (id) => {
    const row = rows.find((r) => r.user_id === id);
    return [row.equipped_frame, row.equipped_title];
  };
  assert.deepEqual(worn(sara), ['frame_pencil', 'title_margins']);
  assert.deepEqual(worn(omar), [null, null]);
});

test('a credit without a name carries no frame and no title', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  for (const user of [sara, omar]) await giveXp(user, 1350);
  await equip(sara, 'frame', 'frame_pencil');
  await equip(sara, 'title', 'title_margins');
  await equip(omar, 'frame', 'frame_sun');
  await equip(omar, 'title', 'title_colours');
  const post = await db.publish(sara, await db.finishedBoard(sara, omar), { showName: true });

  for (const viewer of [null, sara, omar]) {
    const text = `select public.get_community_feed('newest', 30, p_avatars => true) as a`;
    const [{ a: answer }] = viewer ? await db.as(viewer, text) : await db.asGuest(text);
    const { credits } = answer.posts.find((p) => p.id === post);
    const [shown, hidden] = credits;
    assert.equal(answer.avatars[shown.avatar].equipped_frame, 'frame_pencil');
    assert.equal(answer.avatars[shown.avatar].equipped_title, 'title_margins');
    assert.deepEqual(hidden, { name: null, me: viewer === omar });
    assert.ok(!JSON.stringify(answer).includes('frame_sun'));
    assert.ok(!JSON.stringify(answer).includes('title_colours'));
  }
});

// --- Access -------------------------------------------------------------------

test('the tables are closed, and guests have nothing', async () => {
  const sara = await newUser();
  for (const table of ['rewards', 'achievements', 'user_achievements']) {
    for (const call of [
      `select * from public.${table}`,
      `delete from public.${table}`,
    ]) {
      await refused(db.as(sara, call));
      await refused(db.asGuest(call));
    }
  }
  const insert = `insert into public.user_achievements values ('${sara}', 'level_10')`;
  await refused(db.as(sara, insert));
  for (const helper of [
    `user_xp('${sara}')`,
    `achievement_counts('${sara}')`,
    `grant_achievements('${sara}')`,
    `reward_unlocked('${sara}', 'frame', 'frame_sun')`,
    `level_json('${sara}')`,
  ]) {
    await refused(db.as(sara, `select public.${helper}`));
    await refused(db.asGuest(`select public.${helper}`));
  }
  for (const call of [
    'my_progress()',
    `equip_reward('frame', null)`,
    `set_showcase('{}')`,
    'mark_progress_seen(1)',
    `get_profile_showcase('${sara}')`,
  ]) {
    await refused(db.asGuest(`select public.${call}`));
  }
});

test('everything goes with the account', async () => {
  const sara = await newUser();
  await giveXp(sara, 400);
  await equip(sara, 'frame', 'frame_pencil');
  await pick(sara, ['level_5']);
  await db.sql('delete from auth.users where id = $1', [sara]);
  assert.equal(
    (await db.sql('select 1 from public.user_achievements where user_id = $1', [sara])).length,
    0,
  );
});
