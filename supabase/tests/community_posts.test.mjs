import assert from 'node:assert/strict';
import { after, beforeEach, test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

// Feeds and limits look at every post: start each test without any.
const shared = TestDatabase.create();
beforeEach(async () => {
  db = await shared;
  await db.sql('delete from public.posts');
});
after(() => db.close());

const newUser = () => db.signUp(`artist_${++userCount}`);

const fails = (promise, code, detail) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    if (detail !== undefined) assert.match(`${error.detail}`, detail);
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const withdraw = (userId, post) =>
  db.as(userId, 'select public.withdraw_post($1)', [post]);
const showName = (userId, post, shown = true) =>
  db.as(userId, 'select public.set_post_name_shown($1, $2)', [post, shown]);
const notices = async (userId) =>
  (await db.as(userId, 'select public.my_post_notices() as list'))[0].list;
const boardPosts = (userId, board) =>
  db.as(userId, 'select * from public.get_board_posts($1)', [board.id]);
const strokeIds = async (userId, post, after = 0, limit = 1000) => {
  const text = 'select id from public.get_post_strokes($1, $2, $3)';
  const params = [post, after, limit];
  const rows = userId
    ? await db.as(userId, text, params)
    : await db.asGuest(text, params);
  return rows.map((row) => row.id);
};
const postRow = async (id) =>
  (await db.sql('select * from public.posts where id = $1', [id]))[0];

/** A challenge whose round is being drawn by two members. */
const startRound = async (mode) => {
  const [admin, laila] = [await newUser(), await newUser()];
  const board = await db.createChallenge(admin, { mode });
  await db.join(laila, board, { order: 1 });
  const round = await db.round(admin, board);
  await db.challenge(admin, 'start_challenge_round', round.id);
  return { admin, laila, board, round };
};

/** The same with strokes of both, after the reveal. */
const playRound = async (mode) => {
  const game = await startRound(mode);
  const { admin, laila, round } = game;
  const strokes = {
    admin: await db.saveRoundStrokes(admin, round, 2),
    laila: await db.saveRoundStrokes(laila, round, 3),
  };
  await db.setRemaining(round, -10);
  const revealed = (await db.challenge(admin, 'reveal_challenge_round', round.id)).round;
  const drawingOf = (user) => revealed.drawings.find((d) => d.author_id === user);
  return { ...game, strokes, revealed, drawingOf };
};

// --- What can be published -------------------------------------------------

test('a finished free board, by any of its members', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member);
  const post = await db.publish(member, board);

  const [shown] = await db.feed(null);
  assert.equal(shown.id, post);
  assert.equal(shown.kind, 'board');
  assert.equal(shown.idea, null);
  assert.equal((await postRow(post)).publisher_id, member);
});

test('a scrapbook never, finished or not', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  const board = await db.createBoard(owner, { type: 'scrapbook' });
  await db.join(member, board, { order: 1 });
  await db.saveStrokes(owner, board, 1);
  await fails(db.publish(owner, board), 'scrapbook_not_publishable');
  await db.finish(board);
  for (const user of [owner, member]) {
    await fails(db.publish(user, board), 'scrapbook_not_publishable');
    await fails(
      db.publish(user, board, { round: { id: crypto.randomUUID() } }),
      'scrapbook_not_publishable',
    );
  }
});

test('no board that is still open, or that expired', async () => {
  const user = await newUser();
  const board = await db.createBoard(user);
  await db.saveStrokes(user, board, 1);
  await fails(db.publish(user, board), 'work_not_finished');
  await db.sql(
    `update public.boards set status = 'expired', finished_at = now() where id = $1`,
    [board.id],
  );
  await fails(db.publish(user, board), 'work_not_finished');
});

test('nothing by people who are not on the board', async () => {
  const [owner, stranger] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(owner);
  await fails(db.publish(stranger, board), 'not_a_member');
  await fails(db.publish(stranger, { id: crypto.randomUUID() }), 'not_a_member');
});

test('nothing without ink', async () => {
  const user = await newUser();
  const board = await db.createBoard(user);
  await db.as(user, 'select * from public.save_strokes($1, $2)', [
    board.id,
    JSON.stringify(penStrokes(1).map((s) => ({ ...s, tool: 'eraser' }))),
  ]);
  await db.finish(board);
  await fails(db.publish(user, board), 'empty_work');
});

test('a team round once it is over, also while the board goes on', async () => {
  const { admin, laila, board, round } = await startRound('team');
  await db.saveRoundStrokes(admin, round, 1);
  await fails(db.publish(laila, board, { round }), 'work_not_finished');
  await db.setRemaining(round, -1);
  await fails(db.publish(laila, board, { round }), 'work_not_finished');

  // Right after the reveal the last strokes can still arrive.
  await db.challenge(admin, 'reveal_challenge_round', round.id);
  await fails(db.publish(laila, board, { round }), 'work_not_finished');
  await db.setRemaining(round, -10);
  const post = await db.publish(laila, board, { round });

  const [shown] = await db.feed(null);
  assert.equal(shown.id, post);
  assert.equal(shown.kind, 'team');
  assert.equal(shown.credits.length, 2);
});

test('no round that never started', async () => {
  const admin = await newUser();
  const board = await db.createChallenge(admin);
  const round = await db.round(admin, board);
  await fails(db.publish(admin, board, { round }), 'work_not_finished');
  await db.finish(board);
  await fails(db.publish(admin, board, { round }), 'work_not_finished');
});

test('a round whose board was finished in the middle of it', async () => {
  const { admin, board, round } = await startRound('team');
  await db.saveRoundStrokes(admin, round, 1);
  await db.finish(board);
  assert.ok(await db.publish(admin, board, { round }));
});

test('a versus drawing only by its author', async () => {
  const { admin, laila, board, round, drawingOf } = await playRound('versus');
  const hers = drawingOf(laila);
  // Not even by the admin and owner of the board.
  await fails(db.publish(admin, board, { round, drawing: hers }), 'not_your_drawing');

  const post = await db.publish(laila, board, { round, drawing: hers });
  const [shown] = await db.feed(admin);
  assert.equal(shown.id, post);
  assert.equal(shown.kind, 'versus');
  assert.deepEqual(shown.credits, [{ name: null, me: false }]);
  // The others have no part in it.
  assert.deepEqual(await notices(admin), []);
  await fails(withdraw(admin, post), 'not_credited');
});

test('a versus drawing not before the reveal', async () => {
  const { laila, board, round } = await startRound('versus');
  await db.saveRoundStrokes(laila, round, 1);
  const [drawing] = (await db.round(laila, board)).drawings;
  await fails(db.publish(laila, board, { round, drawing }), 'work_not_finished');
});

test('a drawing without an author belongs to nobody', async () => {
  const { admin, laila, board, round, drawingOf } = await playRound('versus');
  const hers = drawingOf(laila);
  await db.as(laila, 'select public.delete_my_account()');
  await fails(db.publish(admin, board, { round, drawing: hers }), 'not_your_drawing');
});

test('the work must match the board', async () => {
  const { admin, board, round, drawingOf } = await playRound('versus');
  const team = await playRound('team');
  const free = await db.finishedBoard(admin);
  const mine = drawingOf(admin);

  for (const [user, target, work] of [
    // A versus round has no drawing of everyone.
    [admin, board, { round }],
    // A challenge is not one drawing.
    [admin, board, {}],
    // Rounds and drawings of other boards.
    [admin, board, { round: team.round }],
    [team.admin, team.board, { round: team.round, drawing: mine }],
    [admin, board, { round, drawing: { id: crypto.randomUUID() } }],
    [admin, free, { round, drawing: mine }],
  ]) {
    await fails(db.publish(user, target, work), 'work_not_found');
  }
});

// --- Once, and never again -------------------------------------------------

test('each work once', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member);
  await db.publish(owner, board);
  await fails(db.publish(owner, board), 'already_published');
  await fails(db.publish(member, board), 'already_published');

  // Drawings of one round are works of their own.
  const { admin, laila, board: challenge, round, drawingOf } = await playRound('versus');
  await db.publish(admin, challenge, { round, drawing: drawingOf(admin) });
  await db.publish(laila, challenge, { round, drawing: drawingOf(laila) });
  await fails(
    db.publish(laila, challenge, { round, drawing: drawingOf(laila) }),
    'already_published',
  );
});

test('the table itself refuses a work twice', async () => {
  const user = await newUser();
  const board = await db.finishedBoard(user);
  await db.publish(user, board);
  await assert.rejects(
    db.sql(`insert into public.posts (kind, board_id) values ('board', $1)`, [board.id]),
    { code: '23505' },
  );
});

test('any credited member withdraws, for good', async () => {
  const [owner, member, third] = [await newUser(), await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member, third);
  const post = await db.publish(owner, board);

  await withdraw(third, post);

  assert.deepEqual(await db.feed(null), []);
  assert.deepEqual(await db.feed(owner), []);
  for (const user of [owner, member, third]) {
    await fails(db.publish(user, board), 'work_withdrawn');
    await fails(strokeIds(user, post), 'post_not_found');
  }
  await fails(strokeIds(null, post), 'post_not_found');
  // Again changes nothing, and the name cannot be shown any more either.
  await withdraw(owner, post);
  await fails(showName(owner, post), 'work_withdrawn');
  assert.equal((await postRow(post)).status, 'withdrawn');
});

test('strangers cannot withdraw', async () => {
  const [owner, stranger] = [await newUser(), await newUser()];
  const post = await db.publish(owner, await db.finishedBoard(owner));
  await fails(withdraw(stranger, post), 'not_credited');
  await fails(withdraw(stranger, crypto.randomUUID()), 'post_not_found');
  assert.equal((await postRow(post)).status, 'published');
});

test('6 posts in 24 hours, withdrawn ones included', async () => {
  const [user, friend] = [await newUser(), await newUser()];
  const boards = [];
  for (let i = 0; i < 8; i++) boards.push(await db.finishedBoard(user, friend));
  const posts = [];
  for (const board of boards.slice(0, 6)) posts.push(await db.publish(user, board));

  await fails(db.publish(user, boards[6]), 'publish_limit', /^8[0-9]{4}$/);
  await withdraw(user, posts[0]);
  await fails(db.publish(user, boards[6]), 'publish_limit');
  // It is the limit of one user, not of the board.
  await db.publish(friend, boards[6]);

  await db.sql(
    `update public.posts set created_at = now() - interval '24 hours 1 second' where id = $1`,
    [posts[0]],
  );
  await db.publish(user, boards[7]);
});

// --- Consent ---------------------------------------------------------------

test('everyone is anonymous unless they say so', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member);
  const post = await db.publish(owner, board);
  const names = async () => (await db.feed(null))[0].credits.map((c) => c.name);

  assert.deepEqual(await names(), [null, null]);
  await showName(member, post);
  assert.deepEqual(await names(), [`artist_${userCount}`, null]);
  await showName(member, post, false);
  assert.deepEqual(await names(), [null, null]);
});

test('the publisher decides about their own name only', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member);
  await db.publish(owner, board, { showName: true });
  const [shown] = await db.feed(member);
  assert.deepEqual(shown.credits, [
    {
      name: `artist_${userCount - 1}`,
      me: false,
      avatar: shown.credits[0].avatar,
    },
    { name: null, me: true },
  ]);
  assert.equal(shown.name_shown, false);

  const stranger = await newUser();
  await fails(showName(stranger, shown.id), 'not_credited');
  assert.equal((await db.feed(stranger))[0].name_shown, null);
});

test('a post never says who is behind it', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member);
  const post = await db.publish(owner, board);
  const strokes = await db.asGuest('select * from public.get_post_strokes($1)', [post]);
  const everything = JSON.stringify([await db.feed(null), strokes]);
  for (const secret of [owner, member, 'artist_', board.id, board.code, board.title]) {
    assert.ok(!everything.includes(secret), secret);
  }
});

test('own ideas stay private, ideas of the app are shown', async () => {
  const { admin, laila, board, round: first } = await startRound('team');
  await db.saveRoundStrokes(admin, first, 1);
  await db.finish(board);
  await db.publish(admin, board, { round: first });
  const [prompt] = first.candidates;
  assert.deepEqual((await db.feed(null))[0].idea, {
    mood: prompt.mood,
    text_ar: prompt.text_ar,
    text_en: prompt.text_en,
  });

  const own = await db.createChallenge(admin);
  await db.join(laila, own, { order: 1 });
  const round = await db.round(admin, own);
  const idea = crypto.randomUUID();
  await db.challenge(admin, 'add_challenge_candidate', round.id, idea, null, 'a secret');
  await db.challenge(admin, 'vote_challenge_candidate', round.id, idea);
  await db.challenge(admin, 'start_challenge_round', round.id);
  await db.saveRoundStrokes(admin, round, 1);
  await db.finish(own);
  await db.publish(admin, own, { round });
  const [shown] = await db.feed(null);
  assert.equal(shown.idea, null);
  assert.ok(!JSON.stringify(shown).includes('a secret'));
});

test('the others get a notice, the publisher does not', async () => {
  const [owner, member, third] = [await newUser(), await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member, third);
  const post = await db.publish(member, board);

  assert.deepEqual(await notices(member), []);
  for (const user of [owner, third]) {
    const [notice, ...more] = await notices(user);
    assert.deepEqual(more, []);
    assert.equal(notice.seen, false);
    assert.equal(notice.post.id, post);
    assert.equal(notice.post.name_shown, false);
  }

  // It stays after a withdrawal, and says so.
  await withdraw(owner, post);
  assert.equal((await notices(third))[0].post.status, 'withdrawn');
});

test('notices are seen up to the last one that was read', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  await db.publish(owner, await db.finishedBoard(owner, member));
  const [read] = await notices(member);
  await db.publish(owner, await db.finishedBoard(owner, member));
  await db.as(member, 'select public.mark_post_notices_seen($1)', [read.id]);
  assert.deepEqual((await notices(member)).map((n) => n.seen), [false, true]);
  // Only their own.
  await db.as(owner, 'select public.mark_post_notices_seen($1)', [Number(read.id) + 100]);
  assert.deepEqual((await notices(member)).map((n) => n.seen), [false, true]);
});

test('whoever drew and left is credited and told too', async () => {
  const [owner, left, silent] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(left, board, { order: 1 });
  await db.join(silent, board, { order: 2 });
  await db.saveStrokes(owner, board, 1);
  await db.saveStrokes(left, board, 1);
  // Someone who leaves without having drawn anything has no part in it.
  for (const user of [left, silent]) {
    await db.as(user, 'select public.leave_board($1)', [board.id]);
  }
  await db.finish(board);
  const post = await db.publish(owner, board);

  assert.equal((await notices(left)).length, 1);
  assert.equal((await notices(silent)).length, 0);
  await withdraw(left, post);
});

// --- Reading ---------------------------------------------------------------

test('the strokes of a post are those of the work, for guests too', async () => {
  const { admin, laila, board, round, strokes, drawingOf } = await playRound('versus');
  const hers = await db.publish(laila, board, { round, drawing: drawingOf(laila) });
  const ids = strokes.laila.map((s) => s.id);
  for (const reader of [null, admin, laila, await newUser()]) {
    assert.deepEqual(await strokeIds(reader, hers), ids);
  }
  // Page by page.
  const [first] = await db.asGuest(
    'select * from public.get_post_strokes($1, 0, 1)',
    [hers],
  );
  assert.deepEqual(
    Object.keys(first).sort(),
    ['brush', 'color', 'id', 'paint_order', 'points', 'seq', 'shape', 'tool', 'width'],
  );
  assert.deepEqual(await strokeIds(null, hers, first.seq, 1), [ids[1]]);

  const team = await playRound('team');
  const post = await db.publish(team.admin, team.board, { round: team.round });
  assert.deepEqual(
    await strokeIds(null, post),
    [...team.strokes.admin, ...team.strokes.laila].map((s) => s.id),
  );

  const free = await db.finishedBoard(admin, laila);
  assert.equal((await strokeIds(null, await db.publish(admin, free))).length, 2);
});

test('the newest feed comes in pages without gaps or repeats', async () => {
  const [user, reader] = [await newUser(), await newUser()];
  const posts = [];
  for (let i = 0; i < 5; i++) {
    posts.unshift(await db.publish(user, await db.finishedBoard(user)));
  }
  // Two at the very same time.
  await db.sql(
    `update public.posts
     set created_at = (select created_at from public.posts where id = $1)
     where id = $2`,
    [posts[1], posts[2]],
  );
  const seen = [];
  let before;
  while (true) {
    const page = await db.feed(reader, 'newest', { limit: 2, before });
    seen.push(...page.map((p) => p.id));
    if (page.length < 2) break;
    before = page.at(-1);
  }
  assert.deepEqual([...seen].sort(), [...posts].sort());
  assert.deepEqual([seen[0], ...seen.slice(3)], [posts[0], ...posts.slice(3)]);
});

test('members see what of their board was published', async () => {
  const { admin, laila, board, round, drawingOf } = await playRound('versus');
  await db.publish(laila, board, { round, drawing: drawingOf(laila) });
  // Published as "another artist": the others are not told whose it is.
  assert.deepEqual(await boardPosts(admin, board), []);
  assert.deepEqual(
    (await boardPosts(laila, board)).map((p) => [p.drawing_id, p.status, p.name_shown]),
    [[drawingOf(laila).id, 'published', false]],
  );

  const team = await playRound('team');
  const post = await db.publish(team.admin, team.board, {
    round: team.round,
    showName: true,
  });
  await withdraw(team.laila, post);
  assert.deepEqual(
    (await boardPosts(team.admin, team.board)).map((p) => [
      p.round_id,
      p.status,
      p.name_shown,
    ]),
    [[team.round.id, 'withdrawn', true]],
  );
  const late = await newUser();
  await fails(boardPosts(late, team.board), 'not_a_member');
  await db.join(late, team.board, { order: 5 });
  assert.equal((await boardPosts(late, team.board))[0].name_shown, null);
});

test('own posts can always be found again', async () => {
  const [owner, member] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(owner, member);
  const post = await db.publish(owner, board);
  const gone = await db.publish(owner, await db.finishedBoard(owner, member));
  await withdraw(member, gone);
  await db.publish(owner, await db.finishedBoard(owner));
  await db.as(member, 'select public.leave_board($1)', [board.id]);

  const [row] = await db.as(member, 'select public.my_posts() as posts');
  assert.deepEqual(row.posts.map((p) => p.id), [post]);
  const [page] = await db.as(owner, 'select public.my_posts(1) as posts');
  const [next] = await db.as(owner, 'select public.my_posts(1, $1, $2) as posts', [
    page.posts[0].created_at,
    page.posts[0].id,
  ]);
  assert.equal(next.posts[0].id, post);
});

// --- Who may call what -----------------------------------------------------

test('guests read, and nothing else', async () => {
  const user = await newUser();
  const board = await db.finishedBoard(user);
  const post = await db.publish(user, board);
  assert.equal((await db.feed(null)).length, 1);
  assert.equal((await db.feed(null, 'top')).length, 0);
  assert.equal((await strokeIds(null, post)).length, 1);

  for (const call of [
    `publish_work('${board.id}')`,
    `withdraw_post('${post}')`,
    `set_post_name_shown('${post}', true)`,
    `set_post_reaction('${post}', 'love', true)`,
    `set_post_hidden('${post}', true)`,
    `report_post('${post}', 'spam')`,
    `get_board_posts('${board.id}')`,
    'my_posts()',
    'my_post_notices()',
    'mark_post_notices_seen(1)',
  ]) {
    await refused(db.asGuest(`select public.${call}`));
  }
});

test('an account without a profile only reads, like a guest', async () => {
  const [{ id }] = await db.sql(
    `insert into auth.users (email, raw_app_meta_data)
     values ('incomplete@example.com', '{"provider": "google"}') returning id`,
  );
  const user = await newUser();
  const post = await db.publish(user, await db.finishedBoard(user));
  assert.equal((await db.feed(id)).length, 1);
  await fails(
    db.as(id, `select public.set_post_reaction($1, 'love', true)`, [post]),
    'profile_required',
  );
  await fails(db.report(id, post), 'profile_required');
});

test('the tables cannot be read or written directly', async () => {
  const user = await newUser();
  await db.publish(user, await db.finishedBoard(user));
  for (const table of [
    'posts',
    'post_credits',
    'post_notices',
    'post_reactions',
    'post_hidden_by_user',
    'post_reports',
  ]) {
    await refused(db.asGuest(`select * from public.${table}`));
    await refused(db.as(user, `select * from public.${table}`));
    await refused(db.as(user, `delete from public.${table}`));
    await refused(db.as(user, `insert into public.${table} default values`));
  }
  assert.deepEqual(
    await db.sql(
      `select relname from pg_class
       where relnamespace = 'public'::regnamespace and relkind = 'r'
         and not relrowsecurity`,
    ),
    [],
  );
});

test('internal functions are not part of the API', async () => {
  const [{ names }] = await db.sql(
    `select array_agg(p.proname::text order by p.proname) as names
     from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and p.prorettype <> 'trigger'::regtype
       and p.proname ~ '(post|publish|communit|report|moderat)'
       and has_function_privilege('authenticated', p.oid, 'execute')`,
  );
  assert.deepEqual(names, [
    'add_post_title',
    'get_board_posts',
    'get_community_feed',
    'get_event_posts',
    'get_post_strokes',
    'mark_post_notices_seen',
    'my_post_notices',
    'my_posts',
    'publish_work',
    'report_post',
    'set_post_hidden',
    'set_post_name_shown',
    'set_post_reaction',
    'withdraw_post',
  ]);
});
