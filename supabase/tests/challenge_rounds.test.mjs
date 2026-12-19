import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`player_${++userCount}`);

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

/** A challenge with an admin and members, in its first round. */
const setUp = async ({ members = 2, ...options } = {}) => {
  const admin = await newUser();
  const board = await db.createChallenge(admin, options);
  const others = [];
  for (let i = 1; i < members; i++) {
    const user = await newUser();
    await db.join(user, board, { order: i });
    others.push(user);
  }
  return {
    admin,
    board,
    others,
    member: others[0],
    everyone: [admin, ...others],
    round: await db.round(admin, board),
  };
};

const addCard = (userId, round, { mood = null, text = null, id = crypto.randomUUID() } = {}) =>
  db.challenge(userId, 'add_challenge_candidate', round.id, id, mood, text);
const vote = (userId, round, candidate) =>
  db.challenge(userId, 'vote_challenge_candidate', round.id, candidate.id);
const ready = (userId, round, isReady = true) =>
  db.challenge(userId, 'set_challenge_ready', round.id, isReady);
const start = (userId, round) =>
  db.challenge(userId, 'start_challenge_round', round.id);
const options = (userId, round, mode, minutes) =>
  db.challenge(userId, 'set_challenge_options', round.id, mode, minutes);
const extend = (userId, round) =>
  db.challenge(userId, 'vote_challenge_extension', round.id);
const reveal = (userId, round) =>
  db.challenge(userId, 'reveal_challenge_round', round.id);
const next = (userId, board, after, mode = null, minutes = null) =>
  db.challenge(userId, 'next_challenge_round', board.id, after, mode, minutes);
const history = (userId, board) =>
  db.challenge(userId, 'get_challenge_history', board.id);
const leave = (userId, board) =>
  db.as(userId, 'select public.leave_board($1)', [board.id]);

const minutesLeft = (state) =>
  (Date.parse(state.round.ends_at) - Date.parse(state.server_now)) / 60000;

/** Plays the current round up to its reveal. */
const playRound = async (admin, round) => {
  await start(admin, round);
  await db.setRemaining(round, -1);
  return (await reveal(admin, round)).round;
};

// --- Prompt bank -----------------------------------------------------------

test('the bank has 32 ideas, 8 of each mood, readable by everyone', async () => {
  const query = `select mood, count(*)::int as n from public.challenge_prompts
                 where active group by mood order by mood`;
  const expected = ['cozy', 'eerie', 'nostalgic', 'twist'].map((mood) => ({ mood, n: 8 }));
  assert.deepEqual(await db.asGuest(query), expected);
  assert.deepEqual(await db.as(await newUser(), query), expected);
});

test('clients cannot change the bank', async () => {
  const user = await newUser();
  for (const statement of [
    `insert into public.challenge_prompts (mood, text_ar, text_en) values ('cozy', 'a', 'b')`,
    `update public.challenge_prompts set active = false`,
    `delete from public.challenge_prompts`,
  ]) {
    await assert.rejects(db.as(user, statement), /permission denied/);
    await assert.rejects(db.asGuest(statement), /permission denied/);
  }
});

test('new ideas need only SQL, and retired ones are not drawn', async () => {
  const { admin, round } = await setUp();
  await db.sql(`update public.challenge_prompts set active = false where mood = 'twist'`);
  try {
    await fails(addCard(admin, round, { mood: 'twist' }), 'no_prompt_available');
    await db.sql(
      `insert into public.challenge_prompts (mood, text_ar, text_en)
       values ('twist', 'فكرة جديدة', 'A new idea')`,
    );
    const { round: updated } = await addCard(admin, round, { mood: 'twist' });
    assert.equal(updated.candidates.at(-1).text_en, 'A new idea');
  } finally {
    await db.sql(`delete from public.challenge_prompts where text_en = 'A new idea'`);
    await db.sql(`update public.challenge_prompts set active = true`);
  }
});

// --- Boards ----------------------------------------------------------------

test('a challenge can be public or private, and opens its first round', async () => {
  for (const visibility of ['public', 'private']) {
    const { admin, board } = await setUp({ visibility, mode: 'versus', minutes: 5 });
    assert.equal(board.type, 'challenge');
    assert.equal(board.visibility, visibility);
    const round = await db.round(admin, board);
    assert.equal(round.number, 1);
    assert.equal(round.mode, 'versus');
    assert.equal(round.minutes, 5);
    assert.equal(round.phase, 'picking');
    assert.equal(round.candidates.length, 1);
    assert.equal(round.candidates[0].author_id, null);
    assert.ok(round.candidates[0].text_ar && round.candidates[0].text_en);
  }
});

test('mode and time are checked', async () => {
  const user = await newUser();
  await fails(db.createChallenge(user, { mode: 'solo' }), 'invalid_round_mode');
  await fails(db.createChallenge(user, { minutes: 7 }), 'invalid_round_minutes');
  // Nothing is left behind.
  assert.equal((await db.as(user, 'select * from public.my_boards()')).length, 0);
});

test('older apps create boards as before', async () => {
  const user = await newUser();
  const free = await db.createBoard(user);
  assert.equal(free.type, 'free');
  assert.equal(await db.round(user, free), null);
  const challenge = await db.createBoard(user, { type: 'challenge' });
  const round = await db.round(user, challenge);
  assert.equal(round.mode, 'team');
  assert.equal(round.minutes, 10);
});

test('quick match gives challenges only to apps that can play them', async () => {
  await db.sql(`delete from public.boards where visibility = 'public'`);
  const { board } = await setUp({ visibility: 'public' });
  await fails(
    db.as(await newUser(), 'select * from public.quick_match()'),
    'no_board_available',
  );
  const [match] = await db.as(
    await newUser(),
    'select * from public.quick_match(true)',
  );
  assert.equal(match.id, board.id);
  await db.sql('delete from public.boards where id = $1', [board.id]);
});

test('voice stays for private boards', async () => {
  const open = await setUp({ visibility: 'public' });
  await fails(
    db.as(open.admin, 'select * from public.voice_access($1)', [open.board.id]),
    'voice_not_available',
  );
  const closed = await setUp();
  const rows = await db.as(closed.admin, 'select * from public.voice_access($1)', [
    closed.board.id,
  ]);
  assert.equal(rows.length, 1);
  await db.sql('delete from public.boards where id = $1', [open.board.id]);
});

// --- Access ----------------------------------------------------------------

test('only members can read or change anything', async () => {
  const { admin, board, round } = await setUp();
  const stranger = await newUser();
  await vote(admin, round, round.candidates[0]);

  for (const call of [
    () => db.round(stranger, board),
    () => history(stranger, board),
    () => addCard(stranger, round),
    () => vote(stranger, round, round.candidates[0]),
    () => ready(stranger, round),
    () => options(stranger, round, 'team', 5),
    () => start(stranger, round),
    () => extend(stranger, round),
    () => reveal(stranger, round),
    () => next(stranger, board, 1),
    () => ready(admin, { id: crypto.randomUUID() }),
  ]) {
    await fails(call(), 'not_a_member', String(call));
  }
  for (const table of ['challenge_rounds', 'challenge_candidates', 'challenge_ballots']) {
    const query = `select * from public.${table} where board_id = $1`;
    assert.equal((await db.as(stranger, query, [board.id])).length, 0, table);
    assert.equal((await db.as(admin, query, [board.id])).length, 1, table);
    await assert.rejects(db.asGuest(query, [board.id]), /permission denied/);
    await assert.rejects(
      db.as(admin, `delete from public.${table} where board_id = $1`, [board.id]),
      /permission denied/,
    );
  }
});

test('guests cannot call anything, and helpers are internal', async () => {
  const { admin, round } = await setUp();
  await assert.rejects(
    db.asGuest('select public.get_challenge_state($1)', [round.id]),
    /permission denied/,
  );
  for (const call of [
    `public.begin_challenge_drawing('${round.id}')`,
    `public.count_challenge_ballots('${round.id}')`,
    `public.challenge_round_json('${round.id}')`,
    `public.open_challenge_round('${round.id}', 2, 'team', 5)`,
    `public.touch_challenge_round('${round.id}')`,
    `public.lock_challenge_round('${round.id}', '${admin}')`,
  ]) {
    await assert.rejects(db.as(admin, `select ${call}`), /permission denied/, call);
  }
});

// --- Picking: ideas --------------------------------------------------------

test('any member adds random cards, of any mood or a chosen one', async () => {
  const { admin, member, round } = await setUp();
  await addCard(member, round);
  await addCard(member, round, { mood: 'cozy' });
  const { round: full } = await addCard(admin, round, { mood: 'nostalgic' });

  assert.equal(full.candidates.length, 4);
  assert.deepEqual(
    full.candidates.map((c) => c.author_id),
    [null, member, member, admin],
  );
  assert.equal(full.candidates[2].mood, 'cozy');
  assert.equal(full.candidates[3].mood, 'nostalgic');
  assert.equal(new Set(full.candidates.map((c) => c.text_en)).size, 4, 'no repeats');
  await fails(addCard(member, round), 'candidate_limit');
  await fails(addCard(member, round, { text: 'قطة' }), 'candidate_limit');
});

test('an unknown mood is refused', async () => {
  const { admin, round } = await setUp();
  await fails(addCard(admin, round, { mood: 'scary' }), 'invalid_mood');
});

test('sending the same card again adds nothing', async () => {
  const { member, round } = await setUp();
  const id = crypto.randomUUID();
  const first = await addCard(member, round, { id });
  const second = await addCard(member, round, { id });
  assert.equal(second.round.candidates.length, 2);
  assert.equal(second.round.revision, first.round.revision);
});

test('a board does not see an idea again while there are others', async () => {
  const { admin, board } = await setUp();
  const seen = [];
  for (let number = 1; number <= 8; number++) {
    const round = await db.round(admin, board);
    for (let i = 0; i < 3; i++) await addCard(admin, round);
    seen.push(...(await db.round(admin, board)).candidates.map((c) => c.text_en));
    await playRound(admin, round);
    await next(admin, board, number);
  }
  assert.equal(seen.length, 32);
  assert.equal(new Set(seen).size, 32);
  // Then they start over instead of failing.
  const { round } = await addCard(admin, await db.round(admin, board));
  assert.equal(round.candidates.length, 2);
});

test('own ideas are shown with their author', async () => {
  const { member, round } = await setUp();
  const { round: updated } = await addCard(member, round, { text: '  قطة تعزف البيانو \n' });
  const idea = updated.candidates[1];
  assert.equal(idea.own_text, 'قطة تعزف البيانو');
  assert.equal(idea.author_id, member);
  assert.equal(idea.mood, null);
});

test('own ideas only on private boards', async () => {
  const { admin, member, board, round } = await setUp({ visibility: 'public' });
  await fails(addCard(admin, round, { text: 'قطة' }), 'own_ideas_private_only');
  await fails(addCard(member, round, { text: 'قطة' }), 'own_ideas_private_only');
  assert.equal((await addCard(member, round)).round.candidates.length, 2);
  await db.sql('delete from public.boards where id = $1', [board.id]);
});

test('own ideas have 1 to 60 characters and no control characters', async () => {
  const { member, round } = await setUp();
  for (const text of ['', '   ', '\n\n', 'ا'.repeat(61), 'a\u0007b', 'a\tb']) {
    await fails(addCard(member, round, { text }), 'invalid_idea', JSON.stringify(text));
  }
  await addCard(member, round, { text: 'ا'.repeat(60) });
  const { round: updated } = await addCard(member, round, { text: '🐱'.repeat(60) });
  assert.equal(updated.candidates.length, 3);
});

// --- Picking: votes --------------------------------------------------------

test('each member has one vote and can move it', async () => {
  const { admin, member, round } = await setUp();
  const { round: two } = await addCard(admin, round);
  const [a, b] = two.candidates;
  await vote(admin, round, a);
  await vote(member, round, a);
  const { round: moved } = await vote(member, round, b);
  assert.deepEqual(moved.candidates.map((c) => c.votes), [[admin], [member]]);
  await fails(vote(admin, round, { id: crypto.randomUUID() }), 'candidate_not_found');
});

test('ideas of another round cannot be voted for', async () => {
  const first = await setUp();
  const second = await setUp();
  await fails(
    vote(first.admin, first.round, second.round.candidates[0]),
    'candidate_not_found',
  );
});

test('the idea with the most votes wins', async () => {
  const { admin, others, round } = await setUp({ members: 3 });
  await addCard(admin, round);
  const { round: three } = await addCard(admin, round);
  const [a, , c] = three.candidates;
  await vote(admin, round, a);
  await vote(others[0], round, c);
  await vote(others[1], round, c);
  const state = await start(admin, round);
  assert.equal(state.round.candidate_id, c.id);
});

test('with a tie, or no votes, the first idea wins', async () => {
  const tied = await setUp();
  await addCard(tied.admin, tied.round);
  const { round: three } = await addCard(tied.admin, tied.round);
  await vote(tied.admin, tied.round, three.candidates[2]);
  await vote(tied.member, tied.round, three.candidates[1]);
  assert.equal(
    (await start(tied.admin, tied.round)).round.candidate_id,
    three.candidates[1].id,
  );

  const silent = await setUp();
  await addCard(silent.member, silent.round);
  assert.equal(
    (await start(silent.admin, silent.round)).round.candidate_id,
    silent.round.candidates[0].id,
  );
});

// --- picking -> drawing ----------------------------------------------------

test('the round starts when every member is ready', async () => {
  const { admin, others, round } = await setUp({ members: 3, minutes: 5 });
  assert.equal((await ready(admin, round)).round.phase, 'picking');
  assert.equal((await ready(others[0], round)).round.phase, 'picking');
  await ready(others[0], round, false);
  assert.equal((await ready(others[1], round)).round.phase, 'picking');
  const state = await ready(others[0], round);
  assert.equal(state.round.phase, 'drawing');
  const left = minutesLeft(state);
  assert.ok(left > 4.9 && left <= 5, `${left} minutes left`);
});

test('someone alone can be ready but not start', async () => {
  const { admin, board, round } = await setUp({ members: 1 });
  assert.equal((await ready(admin, round)).round.phase, 'picking');
  await fails(start(admin, round), 'not_enough_members');

  const friend = await newUser();
  await db.join(friend, board, { order: 1 });
  assert.equal((await db.round(admin, board)).phase, 'picking', 'the friend is not ready');
  assert.equal((await ready(friend, round)).round.phase, 'drawing');
});

test('an admin starts without waiting, a member cannot', async () => {
  const { admin, member, round } = await setUp();
  await fails(start(member, round), 'not_admin');
  const state = await start(admin, round);
  assert.equal(state.round.phase, 'drawing');
  // Again, or at the same time as another admin.
  const again = await start(admin, round);
  assert.equal(again.round.started_at, state.round.started_at);
  assert.equal(again.round.revision, state.round.revision);
});

test('when the last one who is not ready leaves, the round starts', async () => {
  const { admin, others, board, round } = await setUp({ members: 3 });
  await ready(admin, round);
  await ready(others[0], round);
  await leave(others[1], board);
  assert.equal((await db.round(admin, board)).phase, 'drawing');
});

test('a member who leaves takes their vote and ready mark along', async () => {
  const { admin, others, board, round } = await setUp({ members: 3 });
  await vote(others[0], round, round.candidates[0]);
  await ready(others[0], round);
  const before = await db.round(admin, board);
  await leave(others[0], board);
  const updated = await db.round(admin, board);
  assert.deepEqual(updated.candidates[0].votes, []);
  assert.deepEqual(updated.ready, []);
  assert.ok(updated.revision > before.revision);
});

test('a round without any idea cannot start', async () => {
  await db.sql('update public.challenge_prompts set active = false');
  try {
    const { admin, member, round } = await setUp();
    assert.deepEqual(round.candidates, []);
    await fails(start(admin, round), 'no_candidates');
    await ready(admin, round);
    assert.equal((await ready(member, round)).round.phase, 'picking');
    await fails(addCard(admin, round), 'no_prompt_available');
    await addCard(admin, round, { text: 'قطة' });
    assert.equal((await start(admin, round)).round.phase, 'drawing');
  } finally {
    await db.sql('update public.challenge_prompts set active = true');
  }
});

test('admins change mode and time before the start, and everyone confirms again', async () => {
  const { admin, member, round } = await setUp();
  await ready(member, round);
  await vote(member, round, round.candidates[0]);
  await fails(options(member, round, 'versus', 15), 'not_admin');
  await fails(options(admin, round, 'duel', 15), 'invalid_round_mode');
  await fails(options(admin, round, 'versus', 20), 'invalid_round_minutes');

  const { round: same } = await options(admin, round, 'team', 10);
  assert.deepEqual(same.ready, [member], 'nothing changed');
  const { round: changed } = await options(admin, round, 'versus', 15);
  assert.equal(changed.mode, 'versus');
  assert.equal(changed.minutes, 15);
  assert.deepEqual(changed.ready, []);
  assert.deepEqual(changed.candidates[0].votes, [member], 'votes stay');
  const state = await start(admin, round);
  assert.ok(minutesLeft(state) > 14.9);
});

test('once drawing started, picking is over', async () => {
  const { admin, member, round } = await setUp();
  await start(admin, round);
  await fails(addCard(member, round), 'round_not_picking');
  await fails(vote(member, round, round.candidates[0]), 'round_not_picking');
  await fails(ready(member, round, false), 'round_not_picking');
  await fails(options(admin, round, 'versus', 5), 'round_not_picking');
  // The ready that came a moment too late is no error.
  assert.equal((await ready(member, round)).round.phase, 'drawing');
});

// --- The extension ---------------------------------------------------------

test('a majority adds 5 minutes, once, in the last 2 minutes', async () => {
  const { admin, others, board, round } = await setUp({ members: 3 });
  await fails(extend(admin, round), 'extension_not_available', 'picking');
  await start(admin, round);
  await fails(extend(admin, round), 'extension_not_available', 'too early');
  await db.setRemaining(round, 121);
  await fails(extend(admin, round), 'extension_not_available', 'a second too early');

  await db.setRemaining(round, 100);
  let state = await extend(admin, round);
  assert.equal(state.round.extended, false);
  assert.deepEqual(state.round.extension_votes, [admin]);
  state = await extend(admin, round);
  assert.equal(state.round.extended, false, 'one vote each');
  const endsAt = Date.parse(state.round.ends_at);
  state = await extend(others[0], round);
  assert.equal(state.round.extended, true);
  assert.equal(Date.parse(state.round.ends_at) - endsAt, 5 * 60000);

  // A repeated request is fine, a second extension is not.
  const again = await extend(others[0], round);
  assert.equal(again.round.ends_at, state.round.ends_at);
  await db.setRemaining(round, 60);
  await fails(extend(others[1], round), 'extension_not_available');
  assert.equal((await db.round(admin, board)).extended, true);
});

test('both of two members must agree to more time', async () => {
  const { admin, member, round } = await setUp();
  await start(admin, round);
  await db.setRemaining(round, 60);
  assert.equal((await extend(member, round)).round.extended, false);
  assert.equal((await extend(admin, round)).round.extended, true);
});

test('when a member leaves, the rest may be a majority for more time', async () => {
  const { admin, others, board, round } = await setUp({ members: 4 });
  await start(admin, round);
  await db.setRemaining(round, 60);
  await extend(admin, round);
  assert.equal((await extend(others[0], round)).round.extended, false, '2 of 4');
  await leave(others[2], board);
  assert.equal((await db.round(admin, board)).extended, true, '2 of 3');
});

test('no extension after the end, or in versus mode', async () => {
  const team = await setUp();
  await start(team.admin, team.round);
  await db.setRemaining(team.round, -1);
  await fails(extend(team.admin, team.round), 'extension_not_available');

  const versus = await setUp({ mode: 'versus' });
  await start(versus.admin, versus.round);
  await db.setRemaining(versus.round, 60);
  await fails(extend(versus.admin, versus.round), 'extension_not_available');
});

// --- drawing -> reveal -> done ---------------------------------------------

test('any member reveals a round once its time is over, and only once', async () => {
  const { admin, member, round } = await setUp();
  await fails(reveal(member, round), 'round_not_drawing');
  await start(admin, round);
  await fails(reveal(member, round), 'round_not_over');
  await db.setRemaining(round, 1);
  await fails(reveal(admin, round), 'round_not_over');

  await db.setRemaining(round, 0);
  const state = await reveal(member, round);
  assert.equal(state.round.phase, 'reveal');
  const again = await reveal(admin, round);
  assert.equal(again.round.phase, 'reveal');
  assert.equal(again.round.revision, state.round.revision);
});

test('an admin opens the next round, with other settings if they like', async () => {
  const { admin, member, board, round } = await setUp();
  await fails(next(admin, board, 1), 'round_not_over', 'picking');
  await start(admin, round);
  await fails(next(admin, board, 1), 'round_not_over', 'drawing');
  await db.setRemaining(round, -1);
  await reveal(admin, round);
  await fails(next(member, board, 1), 'not_admin');

  const { round: second } = await next(admin, board, 1);
  assert.equal(second.number, 2);
  assert.equal(second.phase, 'picking');
  assert.deepEqual([second.mode, second.minutes], ['team', 10]);
  assert.equal(second.candidates.length, 1);
  assert.deepEqual(second.ready, []);
  assert.equal((await history(member, board))[0].phase, 'done');

  // The other admin pressed the button too.
  assert.equal((await next(admin, board, 1)).round.id, second.id);

  await playRound(admin, second);
  const { round: third } = await next(admin, board, 2, 'versus', 5);
  assert.deepEqual([third.number, third.mode, third.minutes], [3, 'versus', 5]);
  await playRound(admin, third);
  await fails(next(admin, board, 3, 'duel'), 'invalid_round_mode');
  await fails(next(admin, board, 3, null, 1), 'invalid_round_minutes');
  assert.equal((await db.round(admin, board)).phase, 'reveal', 'nothing changed');
});

test('boards without rounds have no next one', async () => {
  const user = await newUser();
  await fails(next(user, await db.createBoard(user), 0), 'not_a_challenge');
});

test('a board plays at most 20 rounds', async () => {
  const { admin, board } = await setUp();
  await db.sql('update public.challenge_rounds set number = 20 where board_id = $1', [board.id]);
  await playRound(admin, await db.round(admin, board));
  await fails(next(admin, board, 20), 'round_limit');
});

test('the history has every round that was drawn, in order', async () => {
  const { admin, board, round } = await setUp();
  assert.deepEqual(await history(admin, board), []);
  await start(admin, round);
  assert.deepEqual(await history(admin, board), [], 'not while it is drawn');
  await db.setRemaining(round, -1);
  await reveal(admin, round);
  const { round: second } = await next(admin, board, 1);
  assert.deepEqual((await history(admin, board)).map((r) => r.number), [1]);
  await playRound(admin, second);
  assert.deepEqual((await history(admin, board)).map((r) => r.number), [1, 2]);
});

// --- Closed boards ---------------------------------------------------------

test('a finished board ends its round, whatever the phase', async () => {
  for (const started of [false, true]) {
    const { admin, member, board, round } = await setUp();
    if (started) await start(admin, round);
    await db.as(admin, 'select * from public.vote_finish($1)', [board.id]);
    await db.as(member, 'select * from public.vote_finish($1)', [board.id]);

    const state = await db.round(admin, board);
    assert.equal(state.phase, 'done');
    assert.equal((await history(member, board)).length, started ? 1 : 0);
    for (const call of [
      () => addCard(admin, round),
      () => vote(admin, round, round.candidates[0]),
      () => ready(admin, round),
      () => options(admin, round, 'team', 5),
      () => start(admin, round),
      () => extend(admin, round),
      () => reveal(admin, round),
      () => next(admin, board, 1),
    ]) {
      await fails(call(), 'board_closed', String(call));
    }
  }
});

test('challenges expire after 7 days without activity, like other boards', async () => {
  const { admin, board, round } = await setUp();
  await db.sql(
    `update public.boards set last_activity_at = now() - interval '8 days' where id = $1`,
    [board.id],
  );
  await fails(ready(admin, round), 'board_closed');
  await db.sql('select public.expire_inactive_boards()');
  assert.equal((await db.round(admin, board)).phase, 'done');
});

test('changes count as activity', async () => {
  const { admin, board, round } = await setUp();
  await db.sql(
    `update public.boards set last_activity_at = now() - interval '6 days' where id = $1`,
    [board.id],
  );
  await ready(admin, round);
  const [row] = await db.sql(
    `select last_activity_at > now() - interval '1 minute' as fresh
     from public.boards where id = $1`,
    [board.id],
  );
  assert.equal(row.fresh, true);
});

test('a board that loses its last member ends its round', async () => {
  const { admin, member, board } = await setUp();
  await leave(admin, board);
  assert.equal((await db.round(member, board)).phase, 'picking');
  await leave(member, board);
  const [row] = await db.sql(
    'select phase from public.challenge_rounds where board_id = $1',
    [board.id],
  );
  assert.equal(row.phase, 'done');
});

test('deleting a board deletes its rounds', async () => {
  const { admin, board, round } = await setUp({ members: 1 });
  await vote(admin, round, round.candidates[0]);
  await db.as(admin, 'select public.delete_my_account()');
  for (const table of ['challenge_rounds', 'challenge_candidates', 'challenge_ballots']) {
    const rows = await db.sql(`select * from public.${table} where board_id = $1`, [board.id]);
    assert.equal(rows.length, 0, table);
  }
});

test('an own idea stays without a name when its author deletes their account', async () => {
  const { admin, member, board, round } = await setUp({ members: 3 });
  const { round: two } = await addCard(member, round, { text: 'قطة' });
  await vote(admin, round, two.candidates[1]);
  await start(admin, round);
  await db.as(member, 'select public.delete_my_account()');
  const updated = await db.round(admin, board);
  assert.equal(updated.candidate_id, two.candidates[1].id);
  assert.equal(updated.candidates[1].own_text, 'قطة');
  assert.equal(updated.candidates[1].author_id, null);
});

// --- State -----------------------------------------------------------------

test('the state has the time of the server, and every change a higher revision', async () => {
  const { admin, member, board, round } = await setUp();
  const state = await db.challenge(member, 'get_challenge_state', board.id);
  assert.ok(Math.abs(Date.parse(state.server_now) - Date.now()) < 60000);

  let revision = state.round.revision;
  for (const change of [
    () => addCard(member, round),
    () => vote(member, round, round.candidates[0]),
    () => ready(member, round),
    () => options(admin, round, 'team', 15),
    () => start(admin, round),
  ]) {
    const { round: updated } = await change();
    assert.ok(updated.revision > revision, String(change));
    revision = updated.revision;
  }
});
