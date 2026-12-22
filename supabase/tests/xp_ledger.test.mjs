import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = (on = db) => on.signUp(`painter_${++userCount}`);
const refused = (promise) => assert.rejects(promise, { code: '42501' });

/** What a user got for one kind of event, in the order it was granted. */
const amounts = async (userId, kind, on = db) =>
  (
    await on.sql(
      `select amount from public.xp_events
       where user_id = $1 and kind = $2 order by created_at, amount desc`,
      [userId, kind],
    )
  ).map((row) => row.amount);

const ledger = (on = db) =>
  on.sql(
    `select user_id, kind, source_key, amount from public.xp_events
     order by user_id, kind, source_key`,
  );
const total = async (userId, on = db) =>
  (await on.sql('select public.user_xp($1) as xp', [userId]))[0].xp;

const vote = (userId, board) =>
  db.as(userId, 'select * from public.vote_finish($1)', [board.id]);
const react = (userId, post, reaction = 'love', given = true, on = db) =>
  on.as(userId, 'select public.set_post_reaction($1, $2, $3)', [post, reaction, given]);

const startRound = async (mode, on = db) => {
  const [admin, laila] = [await newUser(on), await newUser(on)];
  const board = await on.createChallenge(admin, { mode });
  await on.join(laila, board, { order: 1 });
  const round = await on.round(admin, board);
  await on.challenge(admin, 'start_challenge_round', round.id);
  return { admin, laila, board, round };
};
const reveal = async ({ admin, round }, on = db) => {
  await on.setRemaining(round, -10);
  return (await on.challenge(admin, 'reveal_challenge_round', round.id)).round;
};

// --- Sources ---------------------------------------------------------------

test('finishing a board together, for each member', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  const board = await db.createBoard(sara);
  await db.join(omar, board, { order: 1 });
  await db.saveStrokes(sara, board, 1);
  await vote(sara, board);
  assert.deepEqual(await amounts(sara, 'board_finished'), []);
  await vote(omar, board);
  assert.deepEqual(await amounts(sara, 'board_finished'), [40]);
  assert.deepEqual(await amounts(omar, 'board_finished'), [40]);
});

test('the last vote can also be someone leaving', async () => {
  const [sara, omar, laila] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(sara);
  await db.join(omar, board, { order: 1 });
  await db.join(laila, board, { order: 2 });
  await vote(sara, board);
  await db.as(laila, 'select public.leave_board($1)', [board.id]);
  const [{ status }] = await db.sql('select status from public.boards where id = $1', [board.id]);
  if (status === 'active') await vote(omar, board);
  assert.deepEqual(await amounts(sara, 'board_finished'), [40]);
  assert.deepEqual(await amounts(omar, 'board_finished'), [40]);
  assert.deepEqual(await amounts(laila, 'board_finished'), []);
});

test('a board finished alone gives nothing', async () => {
  const sara = await newUser();
  const board = await db.createBoard(sara);
  await db.saveStrokes(sara, board, 1);
  await vote(sara, board);
  const [{ status }] = await db.sql('select status from public.boards where id = $1', [board.id]);
  assert.equal(status, 'finished');
  assert.deepEqual(await amounts(sara, 'board_finished'), []);
  assert.equal(await total(sara), 0);
});

test('a board that expires gives nothing', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  const board = await db.createBoard(sara);
  await db.join(omar, board, { order: 1 });
  await db.sql(
    `update public.boards set last_activity_at = now() - interval '30 days' where id = $1`,
    [board.id],
  );
  await db.sql('select public.expire_inactive_boards()');
  const [{ status }] = await db.sql('select status from public.boards where id = $1', [board.id]);
  assert.equal(status, 'expired');
  assert.equal(await total(sara), 0);
});

for (const mode of ['team', 'versus']) {
  test(`a ${mode} round, once, with the first ink`, async () => {
    const { admin, laila, round } = await startRound(mode);
    assert.deepEqual(await amounts(admin, 'challenge_round'), []);
    await db.as(admin, 'select * from public.save_round_strokes($1, $2)', [
      round.id,
      JSON.stringify(penStrokes(1).map((s) => ({ ...s, tool: 'eraser' }))),
    ]);
    assert.deepEqual(await amounts(admin, 'challenge_round'), []);
    await db.saveRoundStrokes(admin, round, 2);
    await db.saveRoundStrokes(admin, round, 1);
    assert.deepEqual(await amounts(admin, 'challenge_round'), [15]);
    // Who draws nothing took no part.
    assert.deepEqual(await amounts(laila, 'challenge_round'), []);
  });
}

test('strokes on other boards give nothing', async () => {
  const sara = await newUser();
  await db.saveStrokes(sara, await db.createBoard(sara), 5);
  assert.equal(await total(sara), 0);
});

test('publishing, for the one who publishes', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  await db.publish(sara, await db.finishedBoard(sara, omar));
  assert.deepEqual(await amounts(sara, 'post_published'), [20]);
  assert.deepEqual(await amounts(omar, 'post_published'), []);
});

test('reactions of others, for every artist and once each', async () => {
  const [sara, omar, fan] = [await newUser(), await newUser(), await newUser()];
  const post = await db.publish(sara, await db.finishedBoard(sara, omar));
  await react(fan, post);
  await react(fan, post, 'funny');
  assert.deepEqual(await amounts(sara, 'reaction_received'), [3, 3]);
  assert.deepEqual(await amounts(omar, 'reaction_received'), [3, 3]);

  // Taking it back takes nothing away; giving it again gives nothing.
  await react(fan, post, 'love', false);
  assert.deepEqual(await amounts(sara, 'reaction_received'), [3, 3]);
  await react(fan, post);
  assert.deepEqual(await amounts(sara, 'reaction_received'), [3, 3]);

  // Neither do reactions of the artists themselves.
  await react(omar, post);
  assert.deepEqual(await amounts(sara, 'reaction_received'), [3, 3]);
  assert.deepEqual(await amounts(omar, 'reaction_received'), [3, 3]);
  assert.equal(await total(fan), 0);
});

test('the ledger does not say who reacted', async () => {
  const [sara, fan] = [await newUser(), await newUser()];
  const post = await db.publish(sara, await db.finishedBoard(sara));
  await react(fan, post);
  const [{ source_key: key }] = await db.sql(
    `select source_key from public.xp_events where user_id = $1 and kind = 'reaction_received'`,
    [sara],
  );
  assert.match(key, /^[0-9a-f]{64}$/);
});

test('photos and badges are counted without XP', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  const board = await db.createBoard(sara, { type: 'scrapbook' });
  await db.join(omar, board, { order: 1 });
  await db.addImage(sara, board);
  assert.deepEqual(await amounts(sara, 'photo_added'), [0]);

  const game = await startRound('versus');
  await db.saveRoundStrokes(game.admin, game.round);
  await db.saveRoundStrokes(game.laila, game.round);
  const { drawings } = await reveal(game);
  const hers = drawings.find((d) => d.author_id === game.laila);
  await db.challenge(game.admin, 'give_challenge_badge', game.round.id, hers.id, 'funny');
  assert.deepEqual(await amounts(game.laila, 'badge_received'), [0]);
  assert.deepEqual(await amounts(game.admin, 'badge_received'), []);
});

// --- Once, and not too much -------------------------------------------------

test('the same event never counts twice', async () => {
  const sara = await newUser();
  const grant = () =>
    db.sql(`select public.grant_xp($1, 'board_finished', 'the board')`, [sara]);
  await grant();
  await grant();
  assert.deepEqual(await amounts(sara, 'board_finished'), [40]);
  await assert.rejects(
    db.sql(
      `insert into public.xp_events (user_id, kind, source_key, amount)
       values ($1, 'board_finished', 'the board', 40)`,
      [sara],
    ),
    { code: '23505' },
  );
});

test('each kind has a daily cap', async () => {
  const rules = await db.sql('select * from public.xp_rules()');
  assert.equal(rules.length, 6);
  for (const { kind, amount, daily_cap: cap } of rules) {
    const sara = await newUser();
    const events = amount === 0 ? 3 : Math.ceil(cap / amount) + 2;
    for (let i = 0; i < events; i++) {
      await db.sql('select public.grant_xp($1, $2, $3)', [sara, kind, `event ${i}`]);
    }
    const given = await amounts(sara, kind);
    // Beyond the cap they are kept, for achievements.
    assert.equal(given.length, events, kind);
    assert.equal(given.reduce((sum, a) => sum + a, 0), cap, kind);
  }
});

test('the cap is for one day and one kind', async () => {
  const sara = await newUser();
  const grant = (kind, key) =>
    db.sql('select public.grant_xp($1, $2, $3)', [sara, kind, key]);
  for (let i = 0; i < 4; i++) await grant('board_finished', `day 1, ${i}`);
  assert.equal(await total(sara), 120);
  await grant('challenge_round', 'a round');
  assert.equal(await total(sara), 135);

  await db.sql(
    `update public.xp_events set created_at = created_at - interval '1 day' where user_id = $1`,
    [sara],
  );
  // An event the cap swallowed does not come back the next day.
  await grant('board_finished', 'day 1, 3');
  assert.equal(await total(sara), 135);
  await grant('board_finished', 'day 2');
  assert.equal(await total(sara), 175);
});

test('XP stays when a board or a post is deleted, and goes with the account', async () => {
  const [sara, omar] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(sara, omar);
  await db.publish(sara, board);
  assert.equal(await total(sara), 60);
  await db.sql('delete from public.boards where id = $1', [board.id]);
  assert.equal(await total(sara), 60);
  await db.sql('delete from auth.users where id = $1', [sara]);
  assert.equal((await db.sql('select 1 from public.xp_events where user_id = $1', [sara])).length, 0);
});

// --- Levels ----------------------------------------------------------------

test('levels follow a gentle curve', async () => {
  const needed = await db.sql(
    `select n as level, public.xp_for_level(n) as xp from generate_series(1, 200) as n order by n`,
  );
  assert.deepEqual(needed.slice(0, 6).map((r) => r.xp), [0, 50, 141, 260, 400, 559]);
  assert.equal(needed[9].xp, 1350);
  for (let i = 1; i < needed.length; i++) {
    assert.ok(needed[i].xp > needed[i - 1].xp);
  }
  // Right at the start of every level, and one XP before it.
  const wrong = await db.sql(
    `select n from generate_series(1, 200) as n
     where public.level_for_xp(public.xp_for_level(n)) <> n
        or public.level_for_xp(public.xp_for_level(n + 1) - 1) <> n`,
  );
  assert.deepEqual(wrong, []);
  const [odd] = await db.sql(
    'select public.level_for_xp(0) as zero, public.level_for_xp(-5) as negative',
  );
  assert.deepEqual(odd, { zero: 1, negative: 1 });
});

// --- Access ----------------------------------------------------------------

test('clients cannot reach the ledger or its functions', async () => {
  const sara = await newUser();
  const calls = [
    'select * from public.xp_events',
    `insert into public.xp_events (user_id, kind, source_key, amount)
     values ('${sara}', 'board_finished', 'x', 1000)`,
    'update public.xp_events set amount = 1000',
    'delete from public.xp_events',
    `select public.grant_xp('${sara}', 'board_finished', 'x')`,
    'select * from public.xp_rules()',
    'select public.level_for_xp(1)',
    'select public.xp_for_level(1)',
    `select public.reaction_source_key('${sara}', '${sara}', 'love')`,
  ];
  for (const call of calls) {
    await refused(db.as(sara, call));
    await refused(db.asGuest(call));
  }
});

// --- The backfill ----------------------------------------------------------

test('what happened before counts once, with the same keys and caps', async (t) => {
  const old = await TestDatabase.create({ before: '20261222220000' });
  t.after(() => old.close());
  const [sara, omar, fan] = [await newUser(old), await newUser(old), await newUser(old)];

  // Five boards on one day: the cap is three. One more on another day.
  const boards = [];
  for (let i = 0; i < 6; i++) boards.push(await old.finishedBoard(sara, omar));
  await old.sql(
    `update public.boards set finished_at = now() - interval '3 days' where id = $1`,
    [boards[5].id],
  );
  await old.finishedBoard(sara);
  const stillOpen = await old.createBoard(sara);
  await old.join(omar, stillOpen, { order: 1 });

  const game = await startRound('versus', old);
  await old.saveRoundStrokes(game.admin, game.round, 2);
  await old.saveRoundStrokes(game.laila, game.round);
  const { drawings } = await reveal(game, old);
  const hers = drawings.find((d) => d.author_id === game.laila);
  await old.challenge(game.admin, 'give_challenge_badge', game.round.id, hers.id, 'funny');

  const post = await old.publish(sara, boards[0]);
  await react(fan, post, 'love', true, old);
  await react(omar, post, 'love', true, old);

  const album = await old.createBoard(sara, { type: 'scrapbook' });
  await old.addImage(sara, album);

  await old.migrate();

  const given = await amounts(sara, 'board_finished', old);
  assert.equal(given.length, 6);
  assert.equal(given.reduce((sum, a) => sum + a, 0), 160);
  assert.deepEqual(await amounts(sara, 'post_published', old), [20]);
  assert.deepEqual(await amounts(sara, 'reaction_received', old), [3]);
  assert.deepEqual(await amounts(omar, 'reaction_received', old), [3]);
  assert.deepEqual(await amounts(sara, 'photo_added', old), [0]);
  assert.deepEqual(await amounts(game.admin, 'challenge_round', old), [15]);
  assert.deepEqual(await amounts(game.laila, 'badge_received', old), [0]);
  assert.equal(await total(fan, old), 0);

  // Achievements too, still to be shown.
  const [row] = await old.as(sara, 'select public.my_progress() as mine');
  const first = row.mine.achievements.find((a) => a.id === 'boards_1');
  assert.equal(first.new, true);
  assert.equal(row.mine.xp, 183);
  assert.equal(row.mine.new_level, 3);

  // The same events live: nothing is granted again.
  const before = await ledger(old);
  await old.sql(
    `update public.boards set status = 'active', finished_at = null where id = any ($1)`,
    [boards.map((b) => b.id)],
  );
  await old.sql(
    `update public.boards set status = 'finished', finished_at = now() where id = any ($1)`,
    [boards.map((b) => b.id)],
  );
  await react(fan, post, 'love', false, old);
  await react(fan, post, 'love', true, old);
  assert.deepEqual(await ledger(old), before);

  // The caps of today go on from there.
  await old.finish(stillOpen);
  assert.equal((await amounts(sara, 'board_finished', old)).reduce((s, a) => s + a, 0), 160);
});
