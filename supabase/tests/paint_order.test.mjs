// The painting order of strokes: given by the app, kept by the server, and
// never the order in which they were saved.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

const migration = '20261224100000';
const mostAhead = 1000000;

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = (of = db) => of.signUp(`order_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, { message: code, code: 'P0001' });

/** New strokes with these paint orders; undefined for none. */
const ordered = (...orders) =>
  penStrokes(orders.length).map((stroke, i) =>
    orders[i] === undefined ? stroke : { ...stroke, paint_order: orders[i] },
  );
const save = (userId, board, strokes) =>
  db.as(userId, 'select * from public.save_strokes($1, $2)', [
    board.id,
    JSON.stringify(strokes),
  ]);
const saveRound = (userId, round, strokes) =>
  db.as(userId, 'select * from public.save_round_strokes($1, $2)', [
    round.id,
    JSON.stringify(strokes),
  ]);
const read = (userId, board) =>
  db.as(userId, 'select * from public.get_board_strokes($1)', [board.id]);
const orders = (rows) => rows.map((row) => row.paint_order);
/** The ids as they are painted. */
const painted = (rows) =>
  [...rows]
    .sort((a, b) => a.paint_order - b.paint_order || (a.id < b.id ? -1 : 1))
    .map((row) => row.id);

const twoMembers = async () => {
  const [sara, laila] = [await newUser(), await newUser()];
  const board = await db.createBoard(sara);
  await db.join(laila, board, { order: 1 });
  return { sara, laila, board };
};
const play = async (mode) => {
  const [sara, laila] = [await newUser(), await newUser()];
  const board = await db.createChallenge(sara, { mode });
  await db.join(laila, board, { order: 1 });
  const round = await db.round(sara, board);
  await db.challenge(sara, 'start_challenge_round', round.id);
  return { sara, laila, board, round };
};

test('whoever saves first does not end up below', async () => {
  const { sara, laila, board } = await twoMembers();
  const hers = ordered(1, 3, 5);
  const others = ordered(2, 4);
  const answer = await save(laila, board, others);
  assert.deepEqual(answer.map((r) => r.id), others.map((s) => s.id));
  assert.deepEqual(orders(answer), [2, 4]);
  assert.deepEqual(orders(await save(sara, board, hers)), [1, 3, 5]);

  const rows = await read(laila, board);
  // Still paged by seq.
  assert.deepEqual(orders(rows), [2, 4, 1, 3, 5]);
  assert.deepEqual(
    rows.map((r) => r.seq),
    rows.map((r) => r.seq).sort((a, b) => a - b),
  );
  assert.deepEqual(painted(rows), [
    hers[0].id, others[0].id, hers[1].id, others[1].id, hers[2].id,
  ]);
});

test('without an order strokes go on top, as an app up to 1.3.1 saves them', async () => {
  const { sara, laila, board } = await twoMembers();
  assert.deepEqual(orders(await save(laila, board, penStrokes(2))), [1, 2]);
  await save(sara, board, ordered(40));
  assert.deepEqual(orders(await save(laila, board, penStrokes(3))), [41, 42, 43]);
  assert.deepEqual(orders(await save(laila, board, ordered(null))), [44]);
});

test('a stroke that is saved again keeps its order', async () => {
  const { sara, board } = await twoMembers();
  const strokes = ordered(7, 9);
  const first = await save(sara, board, strokes);
  await save(sara, board, ordered(20));
  assert.deepEqual(await save(sara, board, strokes), first);
  const others = [{ ...strokes[0], paint_order: 500 }, { ...strokes[1], paint_order: null }];
  assert.deepEqual(await save(sara, board, others), first);
  assert.deepEqual(orders(await read(sara, board)), [7, 9, 20]);
});

test('the pieces of a long line may share one order', async () => {
  const { sara, board } = await twoMembers();
  assert.deepEqual(orders(await save(sara, board, ordered(4, 4, 4))), [4, 4, 4]);
});

test('a wildly high order is lowered and the board goes on', async () => {
  const { sara, laila, board } = await twoMembers();
  await save(sara, board, ordered(10));
  // Exactly as far as it may be.
  assert.deepEqual(orders(await save(sara, board, ordered(10 + mostAhead))), [10 + mostAhead]);
  const top = 10 + mostAhead;

  const wild = ordered(top + 5, top + mostAhead + 1, Number.MAX_SAFE_INTEGER, 1e300);
  const limit = top + mostAhead;
  // Those that are lowered keep their order.
  assert.deepEqual(orders(await save(laila, board, wild)), [
    top + 5, limit + 2, limit + 3, limit + 4,
  ]);
  // Others draw and save as before.
  assert.deepEqual(orders(await save(sara, board, ordered(limit + 5, 3))), [limit + 5, 3]);
  assert.deepEqual(orders(await save(sara, board, penStrokes(1))), [limit + 6]);
});

test('no number of wild saves gets near what an app can count to', async () => {
  const { sara, board } = await twoMembers();
  for (let i = 0; i < 20; i++) await save(sara, board, ordered(1e300, 1e300));
  const [{ highest }] = await db.sql(
    'select max(paint_order) as highest from public.board_strokes where board_id = $1',
    [board.id],
  );
  assert.equal(highest, 20 * (mostAhead + 2));
  // One stroke in each save, on a full board.
  assert.ok((mostAhead + 300) * 20000 < Number.MAX_SAFE_INTEGER / 1000);
});

test('an order that is no whole number from 1 on is refused', async () => {
  const { sara, board } = await twoMembers();
  for (const wrong of [0, -1, -1e300, 1.5, '7', '', true, [1], { n: 1 }]) {
    await fails(save(sara, board, [...penStrokes(1), ...ordered(wrong)]), 'invalid_stroke');
  }
  assert.deepEqual(await read(sara, board), []);
});

test('every round counts for itself', async () => {
  const { sara, laila, round, board } = await play('team');
  assert.deepEqual(orders(await saveRound(sara, round, ordered(5))), [5]);
  assert.deepEqual(orders(await saveRound(laila, round, penStrokes(2))), [6, 7]);
  assert.deepEqual(orders(await db.roundStrokes(laila, round)), [5, 6, 7]);

  await db.setRemaining(round, -10);
  await db.challenge(sara, 'reveal_challenge_round', round.id);
  await db.challenge(sara, 'next_challenge_round', board.id, 1);
  const next = await db.round(sara, board);
  await db.challenge(sara, 'start_challenge_round', next.id);
  assert.deepEqual(orders(await saveRound(laila, next, penStrokes(1))), [1]);
});

test('a versus round says nothing about the others, not even by the order', async () => {
  const { sara, laila, board, round } = await play('versus');
  await saveRound(sara, round, ordered(1, 2, 3, 900));
  // As if nobody else had drawn anything.
  assert.deepEqual(orders(await saveRound(laila, round, penStrokes(2))), [1, 2]);
  assert.deepEqual(orders(await saveRound(laila, round, ordered(1e300))), [2 + mostAhead + 1]);
  assert.equal((await db.roundStrokes(laila, round)).length, 3);
  const direct = await db.as(
    laila,
    'select paint_order from public.board_strokes where board_id = $1 and author_id <> $2',
    [board.id, laila],
  );
  assert.deepEqual(direct, []);

  await db.setRemaining(round, -10);
  await db.challenge(sara, 'reveal_challenge_round', round.id);
  const rows = await db.roundStrokes(laila, round);
  const drawing = rows.find((r) => r.paint_order === 900).drawing_id;
  assert.deepEqual(orders(rows.filter((r) => r.drawing_id === drawing)), [1, 2, 3, 900]);

  const post = await db.publish(sara, board, { round, drawing: { id: drawing } });
  const shown = await db.asGuest('select * from public.get_post_strokes($1)', [post]);
  assert.deepEqual(orders(shown), [1, 2, 3, 900]);
});

test('a published board is painted like the board', async () => {
  const { sara, laila, board } = await twoMembers();
  await save(laila, board, ordered(2, 4, 4));
  await save(sara, board, ordered(1, 3, 4));
  const onBoard = await read(sara, board);
  await db.finish(board);
  const post = await db.publish(sara, board);
  const shown = await db.asGuest('select * from public.get_post_strokes($1)', [post]);
  assert.deepEqual(painted(shown), painted(onBoard));
  assert.deepEqual(orders(shown), [2, 4, 4, 1, 3, 4]);
});

test('nobody writes the order past the functions', async () => {
  const { sara, board } = await twoMembers();
  const [stroke] = await save(sara, board, ordered(1));
  for (const text of [
    `update public.board_strokes set paint_order = 9 where id = '${stroke.id}'`,
    `select * from public.insert_board_strokes('${board.id}', '${sara}', null, null, '[]')`,
    `select public.board_stroke_json_valid('{}')`,
  ]) {
    await assert.rejects(db.as(sara, text), { code: '42501' }, text);
    await assert.rejects(db.asGuest(text), { code: '42501' }, text);
  }
  await assert.rejects(
    db.asGuest('select * from public.save_strokes($1, $2)', [board.id, '[]']),
    { code: '42501' },
  );
  const stranger = await newUser();
  await fails(save(stranger, board, ordered(2)), 'not_a_member');
  await fails(read(stranger, board), 'not_a_member');
});

/** What decides how a function may be used, by its signature. */
const functions = async (of) =>
  new Map(
    (
      await of.sql(
        `select p.oid::regprocedure::text as signature,
                p.proacl::text as acl,
                p.prosecdef as definer, p.provolatile as volatility,
                p.proconfig::text as config,
                pg_get_function_result(p.oid) as result,
                pg_get_function_arguments(p.oid) as arguments
         from pg_proc p
         where p.pronamespace = 'public'::regnamespace`,
      )
    ).map(({ signature, ...rest }) => [signature, rest]),
  );

test('the migration changes nothing else', async (t) => {
  const older = await TestDatabase.create({ before: migration });
  t.after(() => older.close());
  const [sara, laila] = [await newUser(older), await newUser(older)];
  const board = await older.createBoard(sara);
  await older.join(laila, board, { order: 1 });
  await older.saveStrokes(sara, board, 2);
  await older.saveStrokes(laila, board, 2);
  for (const mode of ['team', 'versus']) {
    const challenge = await older.createChallenge(sara, { mode });
    await older.join(laila, challenge, { order: 1 });
    const round = await older.round(sara, challenge);
    await older.challenge(sara, 'start_challenge_round', round.id);
    await older.saveRoundStrokes(sara, round, 2);
    await older.saveRoundStrokes(laila, round, 2);
  }
  const all = () => older.sql('select * from public.board_strokes order by seq');
  const contents = async () => ({
    boards: await older.sql('select * from public.boards order by id'),
    xp: await older.sql('select * from public.xp_events order by user_id, kind, source_key'),
  });
  const [strokes, others, before] = [await all(), await contents(), await functions(older)];
  await older.migrate({ before: '20261224100001' });

  // Painted as they were: by seq.
  assert.equal(strokes.length, 12);
  assert.deepEqual(
    await all(),
    strokes.map((s) => ({ ...s, paint_order: s.seq })),
  );
  assert.deepEqual(await contents(), others);

  const now = await functions(older);
  assert.deepEqual([...now.keys()].sort(), [...before.keys()].sort());
  const changed = [];
  for (const [signature, { result, ...rest }] of now) {
    const { result: old, ...same } = before.get(signature);
    assert.deepEqual(rest, same, signature);
    if (result === old) continue;
    assert.equal(result, old.replace(/\)$/, ', paint_order bigint)'), signature);
    changed.push(signature.replace(/\(.*/, ''));
  }
  assert.deepEqual(changed.sort(), [
    'get_board_strokes', 'get_post_strokes', 'get_round_strokes',
    'insert_board_strokes', 'save_round_strokes', 'save_strokes',
  ]);

  // New strokes go on top of the old ones.
  const [added] = await older.as(laila, 'select * from public.save_strokes($1, $2)', [
    board.id,
    JSON.stringify(penStrokes(1)),
  ]);
  assert.equal(added.paint_order, strokes[3].seq + 1);
});

test('the highest order is found without reading the whole canvas', async () => {
  const { sara, board } = await twoMembers();
  for (let i = 0; i < 4; i++) await save(sara, board, penStrokes(300));
  await db.sql('analyze public.board_strokes');
  const plan = await db.sql(
    `explain select max(s.paint_order) from public.board_strokes s
     where s.board_id = '${board.id}' and s.round_id is null`,
  );
  assert.match(JSON.stringify(plan), /board_strokes_board_paint_order_idx/);
});
