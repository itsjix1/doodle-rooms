import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`painter_${++userCount}`);

const fails = (promise, code, message) =>
  assert.rejects(
    promise,
    (error) => {
      assert.equal(error.message, code);
      assert.equal(error.code, 'P0001');
      return true;
    },
    message,
  );

/** A challenge with three members whose first round is being drawn. */
const setUp = async ({ mode = 'versus', started = true } = {}) => {
  const [admin, laila, omar] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createChallenge(admin, { mode });
  await db.join(laila, board, { order: 1 });
  await db.join(omar, board, { order: 2 });
  const round = await db.round(admin, board);
  if (started) await db.challenge(admin, 'start_challenge_round', round.id);
  return { admin, laila, omar, board, round };
};

const ids = (rows) => rows.map((row) => row.id).sort();
const read = async (userId, round) => ids(await db.roundStrokes(userId, round));
/** What a direct read of the table gives [userId], through RLS alone. */
const readTable = async (userId, round) =>
  ids(
    await db.as(userId, 'select id from public.board_strokes where round_id = $1', [
      round.id,
    ]),
  );
const reveal = async (userId, round) => {
  await db.setRemaining(round, -10);
  return (await db.challenge(userId, 'reveal_challenge_round', round.id)).round;
};
const give = (userId, round, drawing, badge) =>
  db.challenge(userId, 'give_challenge_badge', round.id, drawing.id, badge);
const next = (userId, board, after, mode) =>
  db.challenge(userId, 'next_challenge_round', board.id, after, mode, null);

// --- Versus privacy --------------------------------------------------------

test('while a versus round is drawn, nobody reads the strokes of others', async () => {
  const { admin, laila, omar, round } = await setUp();
  const mine = ids(await db.saveRoundStrokes(admin, round, 3));
  const hers = ids(await db.saveRoundStrokes(laila, round, 2));

  for (const reader of [read, readTable]) {
    assert.deepEqual(await reader(admin, round), mine);
    assert.deepEqual(await reader(laila, round), hers);
    assert.deepEqual(await reader(omar, round), []);
  }
});

test('no other way leads to them', async () => {
  const { admin, laila, board, round } = await setUp();
  const [stroke] = await db.saveRoundStrokes(laila, round, 1);

  assert.deepEqual(
    await db.as(admin, 'select * from public.get_board_strokes($1)', [board.id]),
    [],
  );
  assert.deepEqual(
    await db.as(admin, 'select * from public.board_strokes where id = $1', [stroke.id]),
    [],
  );
  assert.deepEqual(
    await db.as(admin, 'select count(*)::int as n from public.board_strokes where board_id = $1', [
      board.id,
    ]),
    [{ n: 0 }],
  );
  // Not by guessing an id either.
  await fails(
    db.as(admin, 'select * from public.save_round_strokes($1, $2)', [
      round.id,
      JSON.stringify([stroke]),
    ]),
    'stroke_id_conflict',
  );
  // The state says who drew, not what.
  const state = JSON.stringify(await db.round(admin, board));
  assert.ok(!state.includes(stroke.id));
  assert.ok(!state.includes('points'));
});

test('the time being over is not enough, the reveal is', async () => {
  const { admin, laila, round } = await setUp();
  const hers = ids(await db.saveRoundStrokes(laila, round, 2));
  await db.setRemaining(round, -10);
  assert.deepEqual(await read(admin, round), []);
  assert.deepEqual(await readTable(admin, round), []);

  await reveal(laila, round);
  assert.deepEqual(await read(admin, round), hers);
  assert.deepEqual(await readTable(admin, round), hers);
});

test('after the reveal every member sees every drawing, and nobody else', async () => {
  const { admin, laila, omar, board, round } = await setUp();
  await db.saveRoundStrokes(admin, round, 2);
  await db.saveRoundStrokes(laila, round, 1);
  const revealed = await reveal(omar, round);

  assert.deepEqual(revealed.drawings.map((d) => d.author_id), [admin, laila]);
  const rows = await db.roundStrokes(omar, round);
  assert.equal(rows.length, 3);
  for (const row of rows) {
    const drawing = revealed.drawings.find((d) => d.id === row.drawing_id);
    assert.equal(drawing.author_id, row.author_id);
  }

  const stranger = await newUser();
  await fails(db.roundStrokes(stranger, round), 'not_a_member');
  assert.deepEqual(await readTable(stranger, round), []);
  await assert.rejects(
    db.asGuest('select * from public.get_round_strokes($1)', [round.id]),
    /permission denied/,
  );

  // Still there after the next round started.
  await next(admin, board, 1);
  assert.equal((await db.roundStrokes(laila, round)).length, 3);
});

test('a board that closes while it is drawn shows the drawings', async () => {
  const { admin, laila, omar, board, round } = await setUp();
  const hers = ids(await db.saveRoundStrokes(laila, round, 2));
  for (const user of [admin, omar]) {
    await db.as(user, 'select * from public.vote_finish($1)', [board.id]);
  }
  assert.deepEqual(await read(admin, round), hers);
  const [played] = await db.challenge(admin, 'get_challenge_history', board.id);
  assert.equal(played.drawings.length, 1);
});

test('someone removed from the board reads nothing any more', async () => {
  const { admin, laila, board, round } = await setUp();
  await db.saveRoundStrokes(laila, round, 2);
  await db.as(admin, 'select public.remove_member($1, $2)', [board.id, laila]);
  await fails(db.roundStrokes(laila, round), 'not_a_member');
  assert.deepEqual(await readTable(laila, round), []);
  await fails(db.saveRoundStrokes(laila, round), 'not_a_member');
});

// --- Team mode -------------------------------------------------------------

test('in team mode everyone sees every stroke at once', async () => {
  const { admin, laila, omar, board, round } = await setUp({ mode: 'team' });
  const all = ids([
    ...(await db.saveRoundStrokes(admin, round, 2)),
    ...(await db.saveRoundStrokes(laila, round, 1)),
  ]);
  assert.deepEqual(await read(omar, round), all);
  assert.deepEqual(await readTable(omar, round), all);
  assert.deepEqual((await db.round(admin, board)).drawings, []);
  assert.ok((await db.roundStrokes(omar, round)).every((s) => s.drawing_id === null));
});

test('each round starts with a fresh canvas', async () => {
  const { admin, laila, board, round } = await setUp({ mode: 'team' });
  await db.saveRoundStrokes(admin, round, 2);
  await reveal(admin, round);
  const { round: second } = await next(admin, board, 1);
  await db.challenge(admin, 'start_challenge_round', second.id);
  assert.deepEqual(await read(laila, second), []);
  const [stroke] = await db.saveRoundStrokes(laila, second, 1);
  assert.deepEqual(await read(admin, second), [stroke.id]);
  assert.equal((await read(admin, round)).length, 2);
});

// --- Saving ----------------------------------------------------------------

test('strokes are taken until 3 seconds after the end', async () => {
  for (const mode of ['team', 'versus']) {
    const { admin, round } = await setUp({ mode });
    await db.setRemaining(round, 5);
    await db.saveRoundStrokes(admin, round);
    await db.setRemaining(round, -2);
    await db.saveRoundStrokes(admin, round);
    // Also when another app already asked for the reveal.
    await db.challenge(admin, 'reveal_challenge_round', round.id);
    await db.saveRoundStrokes(admin, round);
    await db.setRemaining(round, -3.5);
    await fails(db.saveRoundStrokes(admin, round), 'round_time_over');
    assert.equal((await read(admin, round)).length, 3);
  }
});

test('the extension also gives time to save', async () => {
  const { admin, laila, round } = await setUp({ mode: 'team' });
  await db.setRemaining(round, 30);
  await db.challenge(admin, 'vote_challenge_extension', round.id);
  await db.challenge(laila, 'vote_challenge_extension', round.id);
  const [row] = await db.sql(
    'select ends_at > now() + interval \'5 minutes\' as later from public.challenge_rounds where id = $1',
    [round.id],
  );
  assert.equal(row.later, true);
  await db.saveRoundStrokes(admin, round);
});

test('nothing can be drawn before the round starts, or on a closed board', async () => {
  const picking = await setUp({ started: false });
  await fails(db.saveRoundStrokes(picking.admin, picking.round), 'round_not_drawing');

  const { admin, board, round } = await setUp();
  await db.sql(
    `update public.boards set status = 'finished', finished_at = now() where id = $1`,
    [board.id],
  );
  await fails(db.saveRoundStrokes(admin, round), 'board_closed');
});

test('a retry saves nothing twice and returns the same seq', async () => {
  const { admin, board, round } = await setUp();
  const strokes = JSON.stringify(penStrokes(3));
  const save = () =>
    db.as(admin, 'select * from public.save_round_strokes($1, $2)', [round.id, strokes]);
  const first = await save();
  assert.equal(first.length, 3);
  assert.deepEqual(await save(), first);
  assert.equal((await read(admin, round)).length, 3);
  assert.equal((await db.round(admin, board)).drawings.length, 1);
});

test('a stroke id belongs to one round', async () => {
  const { admin, board, round } = await setUp({ mode: 'team' });
  const strokes = await db.saveRoundStrokes(admin, round, 1);
  await reveal(admin, round);
  const { round: second } = await next(admin, board, 1);
  await db.challenge(admin, 'start_challenge_round', second.id);
  await fails(
    db.as(admin, 'select * from public.save_round_strokes($1, $2)', [
      second.id,
      JSON.stringify(strokes),
    ]),
    'stroke_id_conflict',
  );
});

test('the limits of other boards apply', async () => {
  const { admin, board, round } = await setUp({ mode: 'team' });
  const save = (strokes) =>
    db.as(admin, 'select * from public.save_round_strokes($1, $2)', [
      round.id,
      JSON.stringify(strokes),
    ]);
  await fails(save(penStrokes(301)), 'too_many_strokes');
  await fails(save([{ ...penStrokes(1)[0], width: 500 }]), 'invalid_stroke');
  await fails(save({}), 'invalid_stroke');
  await db.sql('update public.boards set stroke_count = 19999 where id = $1', [board.id]);
  await fails(save(penStrokes(2)), 'board_stroke_limit');
  assert.equal((await read(admin, round)).length, 0);
  await save(penStrokes(1));
  await fails(save(penStrokes(1)), 'board_stroke_limit');
});

test('strokes are paged by seq', async () => {
  const { admin, round } = await setUp({ mode: 'team' });
  await db.saveRoundStrokes(admin, round, 5);
  const first = await db.roundStrokes(admin, round, 0, 2);
  const rest = await db.roundStrokes(admin, round, first[1].seq, 10);
  assert.equal(first.length, 2);
  assert.equal(rest.length, 3);
  assert.ok(rest[0].seq > first[1].seq);
});

test('the functions of older apps work on other boards and refuse challenges', async () => {
  const { admin, board } = await setUp({ mode: 'team' });
  await fails(db.saveStrokes(admin, board, 1), 'type_not_available');

  const free = await db.createBoard(admin);
  const strokes = await db.saveStrokes(admin, free, 3);
  const rows = await db.as(admin, 'select * from public.get_board_strokes($1)', [free.id]);
  assert.deepEqual(ids(rows), ids(strokes));
  const friend = await newUser();
  await db.join(friend, free, { order: 1 });
  assert.equal(
    (await db.as(friend, 'select id from public.board_strokes where board_id = $1', [free.id]))
      .length,
    3,
  );
});

// --- Badges ----------------------------------------------------------------

/** A versus round in its reveal, where all three members drew. */
const setUpReveal = async () => {
  const game = await setUp();
  for (const user of [game.admin, game.laila, game.omar]) {
    await db.saveRoundStrokes(user, game.round);
  }
  const revealed = await reveal(game.admin, game.round);
  const drawingOf = (userId) => revealed.drawings.find((d) => d.author_id === userId);
  return { ...game, drawingOf };
};

const badgesOf = (round, userId) =>
  round.drawings.find((d) => d.author_id === userId).badges;

test('members give badges to the drawings of others', async () => {
  const { admin, laila, omar, board, round, drawingOf } = await setUpReveal();
  await give(admin, round, drawingOf(laila), 'creative');
  await give(omar, round, drawingOf(laila), 'creative');
  await give(admin, round, drawingOf(laila), 'funny');
  const { round: updated } = await give(laila, round, drawingOf(omar), 'colors');

  assert.deepEqual(badgesOf(updated, laila), [
    { badge: 'creative', giver_id: admin },
    { badge: 'creative', giver_id: omar },
    { badge: 'funny', giver_id: admin },
  ]);
  assert.deepEqual(badgesOf(updated, omar), [{ badge: 'colors', giver_id: laila }]);
  assert.deepEqual(badgesOf(updated, admin), []);

  const [played] = await db.challenge(omar, 'get_challenge_history', board.id);
  assert.equal(badgesOf(played, laila).length, 3);
});

test('never to your own drawing', async () => {
  const { admin, round, drawingOf } = await setUpReveal();
  await fails(give(admin, round, drawingOf(admin), 'creative'), 'badge_own_drawing');
});

test('each badge at most once per member and round', async () => {
  const { admin, laila, omar, board, round, drawingOf } = await setUpReveal();
  const first = await give(admin, round, drawingOf(laila), 'closest');
  const again = await give(admin, round, drawingOf(laila), 'closest');
  assert.equal(again.round.revision, first.round.revision);
  await fails(give(admin, round, drawingOf(omar), 'closest'), 'badge_already_given');
  // All four are there to give, in every round.
  for (const badge of ['creative', 'colors', 'funny']) {
    await give(admin, round, drawingOf(omar), badge);
  }

  const { round: second } = await next(admin, board, 1);
  await db.challenge(admin, 'start_challenge_round', second.id);
  await db.saveRoundStrokes(omar, second);
  const revealed = await reveal(admin, second);
  await give(admin, second, revealed.drawings[0], 'closest');
});

test('unknown badges and drawings are refused', async () => {
  const { admin, laila, round, drawingOf } = await setUpReveal();
  await fails(give(admin, round, drawingOf(laila), 'best'), 'invalid_badge');
  await fails(give(admin, round, { id: crypto.randomUUID() }, 'funny'), 'drawing_not_found');
  const other = await setUpReveal();
  await fails(give(admin, round, other.drawingOf(other.laila), 'funny'), 'drawing_not_found');
  await fails(give(other.admin, round, drawingOf(laila), 'funny'), 'not_a_member');
});

test('badges are given during the reveal only', async () => {
  const { admin, laila, board, round } = await setUp();
  await db.saveRoundStrokes(laila, round);
  const { drawings } = await db.round(admin, board);
  await fails(give(admin, round, drawings[0], 'funny'), 'badges_not_open');
  await reveal(admin, round);
  await give(admin, round, drawings[0], 'funny');
  await next(admin, board, 1);
  await fails(give(admin, round, drawings[0], 'colors'), 'badges_not_open');
});

test('team rounds have no badges', async () => {
  const { admin, round } = await setUp({ mode: 'team' });
  await db.saveRoundStrokes(admin, round);
  await reveal(admin, round);
  await fails(give(admin, round, { id: crypto.randomUUID() }, 'funny'), 'badges_not_open');
});

test('only members read badges and drawings, and nobody writes them directly', async () => {
  const { admin, laila, board, round, drawingOf } = await setUpReveal();
  await give(admin, round, drawingOf(laila), 'funny');
  const stranger = await newUser();
  for (const table of ['challenge_badges', 'challenge_drawings']) {
    const query = `select * from public.${table} where board_id = $1`;
    assert.ok((await db.as(laila, query, [board.id])).length > 0);
    assert.equal((await db.as(stranger, query, [board.id])).length, 0);
    await assert.rejects(
      db.as(admin, `delete from public.${table} where board_id = $1`, [board.id]),
      /permission denied/,
    );
  }
});

test('drawings and badges stay, without a name, after accounts are deleted', async () => {
  const { admin, laila, omar, board, round, drawingOf } = await setUpReveal();
  await give(laila, round, drawingOf(omar), 'colors');
  await give(omar, round, drawingOf(laila), 'funny');
  await db.as(laila, 'select public.delete_my_account()');
  await db.as(omar, 'select public.delete_my_account()');

  const [played] = await db.challenge(admin, 'get_challenge_history', board.id);
  assert.equal(played.drawings.length, 3, 'the two drawings are not mixed up');
  assert.deepEqual(
    played.drawings.filter((d) => d.author_id === null).map((d) => d.badges),
    [
      [{ badge: 'funny', giver_id: null }],
      [{ badge: 'colors', giver_id: null }],
    ],
  );
  const rows = await db.roundStrokes(admin, round);
  assert.equal(new Set(rows.map((s) => s.drawing_id)).size, 3);
});
