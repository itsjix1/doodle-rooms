// Shapes: strokes that are painted from point to point. The database keeps
// which ones they are, and changes nothing else.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

const migration = '20261224200000';
const square = [100, 100, 300, 100, 300, 300, 100, 300, 100, 100];

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = (of = db) => of.signUp(`shape_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, { message: code, code: 'P0001' });

const stroke = (extra = {}) => ({ ...penStrokes(1, square)[0], ...extra });
const save = (userId, board, strokes, of = db) =>
  of.as(userId, 'select * from public.save_strokes($1, $2)', [
    board.id,
    JSON.stringify(strokes),
  ]);
const saveRound = (userId, round, strokes) =>
  db.as(userId, 'select * from public.save_round_strokes($1, $2)', [
    round.id,
    JSON.stringify(strokes),
  ]);
const read = (userId, board, of = db) =>
  of.as(userId, 'select * from public.get_board_strokes($1)', [board.id]);
const shapes = (rows) => rows.map((row) => row.shape);
const unlockBrush = (userId) =>
  db.sql(
    `insert into public.xp_events (user_id, kind, source_key, amount)
     values ($1, 'board_finished', gen_random_uuid()::text, 50)`,
    [userId],
  );

test('a shape of the pen or the marker comes back as one', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  const sent = [
    stroke({ shape: true, paint_order: 4 }),
    stroke({ shape: true, tool: 'marker' }),
    stroke({ shape: false }),
    stroke(),
    stroke({ shape: false, tool: 'eraser' }),
  ];
  const answer = await save(sara, board, sent);
  // Nothing new in the answer: the app knows what it sent.
  assert.deepEqual(Object.keys(answer[0]), ['id', 'seq', 'paint_order']);
  const rows = await read(sara, board);
  assert.deepEqual(shapes(rows), [true, true, false, false, false]);
  assert.deepEqual(rows.map((r) => r.id), sent.map((s) => s.id));
  for (const row of rows) {
    assert.deepEqual(row.points, square);
    assert.equal(row.brush, null);
  }
});

test('the paint order works the same for shapes', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  const orders = async (...strokes) =>
    (await save(sara, board, strokes)).map((r) => r.paint_order);
  assert.deepEqual(await orders(stroke({ shape: true, paint_order: 7 })), [7]);
  assert.deepEqual(await orders(stroke({ shape: true })), [8]);
  assert.deepEqual(
    await orders(stroke({ shape: true, paint_order: 1e300 }), stroke({ shape: true, paint_order: 3 })),
    [8 + 1000000 + 1, 3],
  );
  await fails(save(sara, board, [stroke({ shape: true, paint_order: 0 })]), 'invalid_stroke');
});

test('only true or false', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  for (const wrong of [null, 'true', 'false', '', 0, 1, [], [true], {}, { shape: true }]) {
    await fails(
      save(sara, board, [stroke(), stroke({ shape: wrong })]),
      'invalid_stroke',
    );
  }
  assert.deepEqual(await read(sara, board), []);
});

test('never the eraser, and never together with a brush', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  await unlockBrush(sara);
  await fails(save(sara, board, [stroke({ shape: true, tool: 'eraser' })]), 'invalid_stroke');
  await fails(save(sara, board, [stroke({ shape: true, brush: 'brush_dip' })]), 'invalid_stroke');
  // Refused as such, not for being locked.
  await fails(save(sara, board, [stroke({ shape: true, brush: 'brush_stars' })]), 'invalid_stroke');
  assert.deepEqual(await read(sara, board), []);

  await save(sara, board, [
    stroke({ shape: true, brush: null }),
    stroke({ shape: false, brush: 'brush_dip' }),
  ]);
  const rows = await read(sara, board);
  assert.deepEqual(rows.map((r) => [r.shape, r.brush]), [[true, null], [false, 'brush_dip']]);
});

test('shapes keep the limits of all strokes', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  for (const wrong of [
    { width: 81 },
    { width: 0 },
    { color: 'red' },
    { points: [] },
    { points: [1, 2, 3] },
    { points: [1.25, 2, 3, 4] },
    { points: [0, 0, 1121, 0] },
    { points: [0, 0, 0, 1481] },
    { points: Array(4002).fill(1) },
  ]) {
    await fails(save(sara, board, [stroke({ shape: true, ...wrong })]), 'invalid_stroke');
  }
  await fails(
    save(sara, board, Array.from({ length: 301 }, () => stroke({ shape: true }))),
    'too_many_strokes',
  );
});

test('a shape that is saved again stays as it is', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  const shape = stroke({ shape: true });
  const line = stroke();
  const first = await save(sara, board, [shape, line]);
  const again = [{ ...shape, shape: false }, { ...line, shape: true }];
  assert.deepEqual(await save(sara, board, again), first);
  assert.deepEqual(shapes(await read(sara, board)), [true, false]);
});

test('rounds and posts have the shapes too', async () => {
  const [sara, laila] = [await newUser(), await newUser()];
  for (const mode of ['team', 'versus']) {
    const board = await db.createChallenge(sara, { mode });
    await db.join(laila, board, { order: 1 });
    const round = await db.round(sara, board);
    await db.challenge(sara, 'start_challenge_round', round.id);
    await saveRound(sara, round, [stroke({ shape: true }), stroke()]);
    await saveRound(laila, round, [stroke({ shape: true, tool: 'marker' })]);

    // Before the reveal of a versus round, only one's own.
    const seen = shapes(await db.roundStrokes(laila, round));
    assert.deepEqual(seen, mode === 'team' ? [true, false, true] : [true]);
    const direct = await db.as(
      laila,
      'select shape from public.board_strokes where board_id = $1 and author_id = $2',
      [board.id, sara],
    );
    assert.equal(direct.length, mode === 'team' ? 2 : 0);

    await db.setRemaining(round, -10);
    await db.challenge(sara, 'reveal_challenge_round', round.id);
    const rows = await db.roundStrokes(laila, round);
    assert.deepEqual(shapes(rows), [true, false, true]);

    const drawing = mode === 'versus' ? { id: rows[0].drawing_id } : undefined;
    const post = await db.publish(sara, board, { round, drawing });
    const shown = await db.asGuest('select * from public.get_post_strokes($1)', [post]);
    assert.deepEqual(shapes(shown), mode === 'team' ? [true, false, true] : [true, false]);
  }

  const board = await db.createBoard(sara);
  await save(sara, board, [stroke(), stroke({ shape: true })]);
  await db.finish(board);
  const post = await db.publish(sara, board);
  const shown = await db.asGuest('select * from public.get_post_strokes($1)', [post]);
  assert.deepEqual(shapes(shown), [false, true]);
});

test('drawn avatars have no shapes', async () => {
  const sara = await newUser();
  const { id, ...drawn } = stroke();
  const set = (strokes) =>
    db.as(sara, 'select public.set_avatar($1, null, $2)', ['drawn', JSON.stringify(strokes)]);
  await set([drawn]);
  for (const shape of [true, false]) await assert.rejects(set([{ ...drawn, shape }]));
});

test('the table refuses it as well', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  const [row] = await save(sara, board, [stroke({ shape: true })]);
  for (const change of [
    `tool = 'eraser', color = null`,
    `brush = 'brush_dip'`,
    'shape = null',
  ]) {
    await assert.rejects(
      db.sql(`update public.board_strokes set ${change} where id = $1`, [row.id]),
      /board_strokes_shape_check|not-null/,
      change,
    );
  }
});

test('nobody sets it past the functions', async () => {
  const [sara, stranger] = [await newUser(), await newUser()];
  const board = await db.createBoard(sara);
  const [row] = await save(sara, board, [stroke()]);
  for (const text of [
    `update public.board_strokes set shape = true where id = '${row.id}'`,
    `insert into public.board_strokes (shape) values (true)`,
    `select * from public.insert_board_strokes('${board.id}', '${sara}', null, null, '[]')`,
    `select public.board_stroke_json_valid('{}')`,
  ]) {
    await assert.rejects(db.as(sara, text), { code: '42501' }, text);
    await assert.rejects(db.asGuest(text), { code: '42501' }, text);
  }
  for (const text of [
    `select * from public.get_board_strokes('${board.id}')`,
    `select * from public.save_strokes('${board.id}', '[]')`,
  ]) {
    await assert.rejects(db.asGuest(text), { code: '42501' }, text);
  }
  await fails(read(stranger, board), 'not_a_member');
  await fails(save(stranger, board, [stroke({ shape: true })]), 'not_a_member');
});

/** Everything about the functions but what they do. */
const functions = async (of) =>
  new Map(
    (
      await of.sql(
        `select p.oid::regprocedure::text as signature,
                p.proacl::text as acl, p.proowner::regrole::text as owner,
                p.prosecdef as definer, p.provolatile as volatility,
                p.proisstrict as strict, p.proconfig::text as config,
                obj_description(p.oid, 'pg_proc') as comment,
                pg_get_function_result(p.oid) as result,
                pg_get_function_arguments(p.oid) as arguments,
                p.prosrc as source
         from pg_proc p
         where p.pronamespace = 'public'::regnamespace`,
      )
    ).map(({ signature, ...rest }) => [signature, rest]),
  );

/** Rights, policies, triggers, indexes and constraints of the strokes. */
const table = async (of) => ({
  acl: await of.sql(
    `select relacl::text, relrowsecurity from pg_class where oid = 'public.board_strokes'::regclass`,
  ),
  columns: await of.sql(
    `select attname, attacl::text from pg_attribute
     where attrelid = 'public.board_strokes'::regclass and attnum > 0 and attname <> 'shape'
     order by attnum`,
  ),
  policies: await of.sql(
    `select policyname, cmd, roles::text, qual, with_check from pg_policies
     where tablename = 'board_strokes' order by policyname`,
  ),
  triggers: await of.sql(
    `select pg_get_triggerdef(oid) as def from pg_trigger
     where tgrelid = 'public.board_strokes'::regclass and not tgisinternal order by tgname`,
  ),
  indexes: await of.sql(
    `select indexdef from pg_indexes where tablename = 'board_strokes' order by indexname`,
  ),
  constraints: await of.sql(
    `select conname, pg_get_constraintdef(oid) as def from pg_constraint
     where conrelid = 'public.board_strokes'::regclass
       and conname <> 'board_strokes_shape_check' and contype <> 'n' order by conname`,
  ),
});

test('the migration changes nothing else', async (t) => {
  const older = await TestDatabase.create({ before: migration });
  t.after(() => older.close());
  const [sara, laila] = [await newUser(older), await newUser(older)];
  const board = await older.createBoard(sara);
  await older.join(laila, board, { order: 1 });
  await save(sara, board, [stroke({ paint_order: 9 }), stroke({ tool: 'eraser' })], older);
  await save(laila, board, [stroke({ paint_order: 2, tool: 'marker' })], older);
  const all = () => older.sql('select * from public.board_strokes order by seq');
  const contents = async () => ({
    boards: await older.sql('select * from public.boards order by id'),
    xp: await older.sql('select * from public.xp_events order by user_id, kind, source_key'),
  });
  const before = {
    strokes: await all(), contents: await contents(),
    functions: await functions(older), table: await table(older),
  };
  await older.migrate({ before: '20261224200001' });

  assert.equal(before.strokes.length, 3);
  assert.deepEqual(await all(), before.strokes.map((s) => ({ ...s, shape: false })));
  assert.deepEqual(await contents(), before.contents);
  assert.deepEqual(await table(older), before.table);

  const now = await functions(older);
  assert.deepEqual([...now.keys()].sort(), [...before.functions.keys()].sort());
  const wider = [];
  const rewritten = [];
  for (const [signature, { result, source, ...rest }] of now) {
    const { result: oldResult, source: oldSource, ...same } = before.functions.get(signature);
    // The rights above all.
    assert.deepEqual(rest, same, signature);
    const name = signature.replace(/\(.*/, '');
    if (source !== oldSource) rewritten.push(name);
    if (result === oldResult) continue;
    assert.equal(result, oldResult.replace(/\)$/, ', shape boolean)'), signature);
    wider.push(name);
  }
  const reading = ['get_board_strokes', 'get_post_strokes', 'get_round_strokes'];
  assert.deepEqual(wider.sort(), reading);
  assert.deepEqual(rewritten.sort(), [
    'board_stroke_json_valid', ...reading, 'insert_board_strokes',
  ]);

  // Without the key, as other apps save, everything goes on as before.
  await save(laila, board, [stroke()], older);
  assert.deepEqual(shapes(await read(sara, board, older)), [false, false, false, false]);
});

test('every function that returns points says what is a shape', async () => {
  const rows = await db.sql(
    `select p.proname as name, pg_get_function_result(p.oid) as result from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and pg_get_function_result(p.oid) like '%points jsonb%' order by 1`,
  );
  assert.deepEqual(rows.map((r) => r.name), [
    'get_board_strokes', 'get_post_strokes', 'get_round_strokes',
  ]);
  for (const { name, result } of rows) assert.match(result, /shape boolean\)$/, name);
});
