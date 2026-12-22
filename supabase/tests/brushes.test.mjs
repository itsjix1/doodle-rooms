import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`brush_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    return true;
  });

const giveXp = (userId, amount) =>
  db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     values ($1, 'board_finished', gen_random_uuid()::text, $2)`,
    [userId, amount],
  );
const save = (userId, board, strokes) =>
  db.as(userId, 'select * from public.save_strokes($1, $2)', [
    board.id,
    JSON.stringify(strokes),
  ]);
const read = (userId, board) =>
  db.as(userId, 'select * from public.get_board_strokes($1)', [board.id]);
const withBrush = (brush, extra = {}) => ({ ...penStrokes(1)[0], brush, ...extra });

test('a brush is saved only when its author unlocked it', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  const board = await db.createBoard(sara);
  await db.join(omar, board, { order: 1 });
  const stroke = withBrush('brush_dashes');
  await fails(save(sara, board, [stroke]), 'brush_locked');
  await giveXp(sara, 50);
  await save(sara, board, [stroke]);
  // What one member unlocked is not for the others.
  await fails(save(omar, board, [withBrush('brush_dashes')]), 'brush_locked');

  const [saved] = await read(omar, board);
  assert.equal(saved.tool, 'pen');
  assert.equal(saved.brush, 'brush_dashes');
});

test('a locked brush refuses the whole request', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  await fails(
    save(sara, board, [...penStrokes(2), withBrush('brush_stars')]),
    'brush_locked',
  );
  assert.deepEqual(await read(sara, board), []);
});

test('an achievement unlocks a brush too', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  await fails(save(sara, board, [withBrush('brush_ribbon')]), 'brush_locked');
  await db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     select $1, 'challenge_round', gen_random_uuid()::text, 0 from generate_series(1, 10)`,
    [sara],
  );
  await save(sara, board, [withBrush('brush_ribbon')]);
  assert.equal((await read(sara, board))[0].brush, 'brush_ribbon');
});

test('unknown and malformed brushes are refused', async () => {
  const sara = await newUser();
  await giveXp(sara, 100000);
  const board = await db.createBoard(sara);
  // Unlocked, but no brushes.
  await fails(save(sara, board, [withBrush('brush_nonsense')]), 'brush_locked');
  for (const stroke of [
    withBrush('title_margins'),
    withBrush('frame_pencil'),
    withBrush(''),
    withBrush(7),
    withBrush({ id: 'brush_dashes' }),
    withBrush('brush_dashes', { tool: 'marker' }),
    withBrush('brush_dashes', { tool: 'eraser' }),
  ]) {
    await fails(save(sara, board, [stroke]), 'invalid_stroke');
  }
  assert.deepEqual(await read(sara, board), []);
});

test('strokes without a brush, or with null, are plain', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  await save(sara, board, [...penStrokes(1), withBrush(null)]);
  assert.deepEqual((await read(sara, board)).map((s) => s.brush), [null, null]);
});

test('saving a stroke again changes nothing', async () => {
  const sara = await newUser();
  await giveXp(sara, 50);
  const board = await db.createBoard(sara);
  const stroke = withBrush('brush_dashes');
  const [first] = await save(sara, board, [stroke]);
  const [second] = await save(sara, board, [stroke]);
  assert.equal(second.seq, first.seq);
  assert.equal((await read(sara, board)).length, 1);
});

test('rounds and posts carry the brush as well', async () => {
  const [admin, laila] = [await newUser(), await newUser()];
  await giveXp(admin, 50);
  const challenge = await db.createChallenge(admin);
  await db.join(laila, challenge, { order: 1 });
  const round = await db.round(admin, challenge);
  await db.challenge(admin, 'start_challenge_round', round.id);
  const saveRound = (userId) =>
    db.as(userId, 'select * from public.save_round_strokes($1, $2)', [
      round.id,
      JSON.stringify([withBrush('brush_dashes')]),
    ]);
  await fails(saveRound(laila), 'brush_locked');
  await saveRound(admin);
  assert.deepEqual((await db.roundStrokes(laila, round)).map((s) => s.brush), ['brush_dashes']);

  const board = await db.createBoard(admin);
  await save(admin, board, [withBrush('brush_dashes')]);
  await db.finish(board);
  const post = await db.publish(admin, board);
  const [stroke] = await db.asGuest('select * from public.get_post_strokes($1)', [post]);
  assert.equal(stroke.brush, 'brush_dashes');
  assert.equal(stroke.tool, 'pen');
});

test('drawn avatars have no brushes', async () => {
  const sara = await newUser();
  await giveXp(sara, 50);
  await assert.rejects(
    db.as(sara, `select public.set_avatar('drawn', null, $1)`, [
      JSON.stringify([withBrush('brush_dashes')]),
    ]),
    { code: 'P0001' },
  );
});
