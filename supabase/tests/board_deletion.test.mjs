import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { penStrokes, TestDatabase, textItem } from './harness.mjs';

let db;
let userCount = 0;
let a, b, c, board;

const newUser = () => db.signUp(`voter_${++userCount}`);
const fails = (promise, code, detail) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    if (detail !== undefined) assert.match(`${error.detail}`, detail);
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const call = async (userId, name, ...params) => {
  const list = params.map((_, i) => `$${i + 1}`).join(', ');
  const [row] = await db.as(userId, `select public.${name}(${list}) as answer`, params);
  return row.answer;
};
const ask = (userId, on = board, alone = false) =>
  call(userId, 'request_board_deletion', on.id, alone);
const vote = (userId, request, agree = true) =>
  call(userId, 'vote_board_deletion', request.id, agree);
const read = (userId, on = board) => call(userId, 'get_board_deletion', on.id);
const leave = (userId, on = board) => call(userId, 'leave_board', on.id);
const exists = async (on = board) =>
  (await db.sql('select 1 from public.boards where id = $1', [on.id])).length === 1;
const deletedAt = (userId, on = board) => call(userId, 'board_deleted_at', on.id);

/** Moves everything about the requests of a board into the past. */
const passes = (interval, on = board) =>
  db.sql(
    `update public.board_deletion_requests
     set created_at = created_at - $2::interval,
         expires_at = expires_at - $2::interval,
         closed_at = closed_at - $2::interval
     where board_id = $1`,
    [on.id, interval],
  );

const boardOf = async (...users) => {
  const made = await db.createBoard(users[0]);
  for (const [i, user] of users.slice(1).entries()) {
    await db.join(user, made, { order: i + 1 });
  }
  return made;
};

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());
beforeEach(async () => {
  [a, b, c] = [await newUser(), await newUser(), await newUser()];
  board = await boardOf(a, b, c);
});

// --- The vote ---------------------------------------------------------------

test('a board nobody asked about has no request', async () => {
  assert.deepEqual(await read(a), { deleted: false, request: null });
});

test('any member can ask, and has said yes with it', async () => {
  const { deleted, request } = await ask(b);
  assert.equal(deleted, false);
  assert.equal(request.started_by, b);
  assert.deepEqual(request.votes, [b]);
  const days = (new Date(request.expires_at) - new Date(request.created_at)) / 864e5;
  assert.equal(days, 7);
  for (const user of [a, b, c]) {
    assert.deepEqual(await read(user), { deleted: false, request });
  }
});

test('the board goes with the last yes, and not before', async () => {
  const { request } = await ask(a);
  const second = await vote(b, request);
  assert.equal(second.deleted, false);
  assert.deepEqual(second.request.votes, [a, b]);
  assert.ok(await exists());

  assert.deepEqual(await vote(c, request), { deleted: true, request: null });
  assert.ok(!(await exists()));
});

test('a yes counts once', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  assert.deepEqual((await vote(b, request)).request.votes, [a, b]);
  assert.deepEqual((await vote(a, request)).request.votes, [a, b]);
  assert.ok(await exists());
});

test('one no cancels it at once', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  assert.deepEqual(await vote(c, request, false), { deleted: false, request: null });
  assert.ok(await exists());
  for (const user of [a, b, c]) assert.equal((await read(user)).request, null);
  // Nothing is left to vote on.
  await fails(vote(c, request), 'deletion_not_pending');
  await fails(vote(b, request, false), 'deletion_not_pending');
});

test('also from someone who said yes, or who asked', async () => {
  let { request } = await ask(a);
  await vote(b, request);
  assert.equal((await vote(b, request, false)).request, null);
  ({ request } = await ask(b));
  assert.equal((await vote(b, request, false)).request, null);
});

test('no answer is a no, not a yes', async () => {
  const { request } = await ask(a);
  assert.equal((await vote(b, request, null)).request, null);
  assert.ok(await exists());
});

test('one request at a time', async () => {
  const { request } = await ask(a);
  await fails(ask(b), 'deletion_pending');
  // Asking again (a retry) gives the same one.
  assert.deepEqual((await ask(a)).request, request);
  await assert.rejects(
    db.sql(
      `insert into public.board_deletion_requests (board_id, expires_at)
       values ($1, now() + interval '1 day')`,
      [board.id],
    ),
    { code: '23505' },
  );
});

test('an answer only counts for the request it was given to', async () => {
  const { request: first } = await ask(a);
  await vote(c, first, false);
  const { request: second } = await ask(b);
  await fails(vote(a, first), 'deletion_not_pending');
  await fails(vote(a, first, false), 'deletion_not_pending');
  assert.deepEqual((await read(a)).request, second);
});

test('works for finished and expired boards too', async () => {
  for (const status of ['finished', 'expired']) {
    const over = await boardOf(a, b);
    await db.sql(
      'update public.boards set status = $2, finished_at = now() where id = $1',
      [over.id, status],
    );
    const { request } = await ask(a, over);
    assert.equal((await vote(b, request)).deleted, true);
  }
});

// --- Expiry and waiting -------------------------------------------------------

test('a request expires after 7 days', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  await passes('6 days 23 hours');
  assert.equal((await read(c)).request.id, request.id);
  await passes('1 hour');
  assert.equal((await read(c)).request, null);
  await fails(vote(c, request), 'deletion_not_pending');
  assert.ok(await exists());
  // Someone else can ask right away.
  assert.equal((await ask(b)).request.started_by, b);
});

test('whoever asked waits 24 hours after a no', async () => {
  const { request } = await ask(a);
  await vote(b, request, false);
  await fails(ask(a), 'deletion_cooldown', /^86400$/);
  await passes('23 hours');
  await fails(ask(a), 'deletion_cooldown', /^3600$/);
  await passes('1 hour');
  assert.equal((await ask(a)).request.started_by, a);
});

test('and 24 hours after it expired', async () => {
  await ask(a);
  await passes('7 days 23 hours');
  await fails(ask(a), 'deletion_cooldown', /^3600$/);
  await passes('1 hour');
  await ask(a);
});

test('the wait after an expiry survives a request of someone else', async () => {
  await ask(a);
  await passes('7 days 1 hour');
  const { request } = await ask(b);
  await vote(c, request, false);
  await fails(ask(a), 'deletion_cooldown');
  await fails(ask(b), 'deletion_cooldown');
  await ask(c);
});

test('the wait is for that board and that member only', async () => {
  const { request } = await ask(a);
  await vote(b, request, false);
  const other = await boardOf(a, b);
  await ask(a, other);
  await ask(b);
});

test('the hourly job forgets old requests, never open or waited-for ones', async () => {
  const left = async () =>
    (
      await db.sql(
        'select id from public.board_deletion_requests where board_id = $1',
        [board.id],
      )
    ).length;
  const { request } = await ask(a);
  await db.sql('select public.expire_inactive_boards()');
  assert.equal(await left(), 1);
  await vote(b, request, false);
  await passes('23 hours');
  await db.sql('select public.expire_inactive_boards()');
  assert.equal(await left(), 1);
  await passes('2 hours');
  await db.sql('select public.expire_inactive_boards()');
  assert.equal(await left(), 0);
});

// --- Members come and go ------------------------------------------------------

test('someone who joins cancels it', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  const d = await newUser();
  await db.join(d, board, { order: 4 });
  assert.equal((await read(d)).request, null);
  await fails(vote(c, request), 'deletion_not_pending');
  await fails(ask(a), 'deletion_cooldown');
  assert.ok(await exists());
});

test('opening the code as a member does not', async () => {
  const { request } = await ask(a);
  await call(b, 'join_board_by_code', board.code);
  assert.equal((await read(b)).request.id, request.id);
});

test('when the last one who did not answer leaves, the board is deleted', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  await leave(c);
  assert.ok(!(await exists()));
  assert.ok(await deletedAt(a));
});

test('or is removed', async () => {
  const { request } = await ask(b);
  await vote(a, request);
  await call(a, 'remove_member', board.id, c);
  assert.ok(!(await exists()));
});

test('or deletes their account, in the app or from the dashboard', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  await call(c, 'delete_my_account');
  assert.ok(!(await exists()));
  assert.ok(await deletedAt(a));

  const third = await newUser();
  board = await boardOf(a, third);
  await ask(a);
  await db.sql('delete from auth.users where id = $1', [third]);
  assert.ok(!(await exists()));
  assert.ok(await deletedAt(a));
});

test('also when that account had a part in everything on the board', async () => {
  for (const remove of [
    () => call(c, 'delete_my_account'),
    () => db.sql('delete from auth.users where id = $1', [c]),
  ]) {
    c = await newUser();
    const book = await db.createBoard(a, { type: 'scrapbook' });
    const free = await db.createBoard(a);
    for (const on of [book, free]) {
      await db.join(b, on, { order: 1 });
      await db.join(c, on, { order: 2 });
      await db.saveStrokes(c, on, 3);
    }
    const image = await db.addImage(c, book);
    await db.upsertItem(c, book, textItem());
    await db.finish(free);
    const post = await db.publish(c, free, { showName: true });
    await db.report(a, post).catch(() => {});
    for (const on of [book, free]) {
      const { request } = await ask(a, on);
      await vote(b, request);
    }
    await remove();
    for (const on of [book, free]) {
      assert.ok(!(await exists(on)));
      assert.ok(await deletedAt(a, on));
    }
    assert.deepEqual(await db.sql('select 1 from public.posts where id = $1', [post]), []);
    const files = await db.asService('select public.media_cleanup_batch() as name');
    assert.ok(files.some((f) => f.name === image.payload.path));
    // Nothing of the others was touched.
    assert.equal((await db.sql('select 1 from public.profiles where id = $1', [a])).length, 1);
  }
});

test('or was the owner, whose board had been handed over by then', async () => {
  const { request } = await ask(b);
  await vote(c, request);
  await call(a, 'delete_my_account');
  assert.ok(!(await exists()));
  assert.ok(await deletedAt(b));
});

test('it stays open while someone who is left has not answered', async () => {
  const { request } = await ask(a);
  await leave(b);
  assert.ok(await exists());
  assert.deepEqual((await read(c)).request.votes, [a]);
  assert.equal((await vote(c, request)).deleted, true);
});

test('the answer of someone who left does not count any more', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  await leave(a);
  const { request: now } = await read(c);
  assert.deepEqual(now.votes, [b]);
  assert.equal(now.id, request.id);
  await fails(vote(a, request), 'not_a_member');
  assert.equal((await vote(c, now)).deleted, true);
});

test('the request of a deleted account goes on', async () => {
  const { request } = await ask(a);
  await call(a, 'delete_my_account');
  const { request: now } = await read(b);
  assert.equal(now.id, request.id);
  assert.equal(now.started_by, null);
  assert.deepEqual(now.votes, []);
  await vote(b, request);
  assert.equal((await vote(c, request)).deleted, true);
});

test('a board that everyone leaves expires as before', async () => {
  const pair = await boardOf(a, b);
  await ask(a, pair);
  await leave(a, pair);
  await leave(b, pair);
  const [row] = await db.sql('select status from public.boards where id = $1', [pair.id]);
  assert.equal(row.status, 'expired');
});

test('leaving a board without a request deletes nothing', async () => {
  await leave(b);
  await leave(c);
  assert.ok(await exists());
});

test('a request that expired deletes nothing when someone leaves', async () => {
  const { request } = await ask(a);
  await vote(b, request);
  await passes('8 days');
  await leave(c);
  assert.ok(await exists());
});

// --- Alone --------------------------------------------------------------------

test('someone who is alone deletes the board after confirming', async () => {
  const own = await db.createBoard(a);
  await fails(ask(a, own), 'deletion_confirm_alone');
  assert.ok(await exists(own));
  assert.deepEqual(await ask(a, own, true), { deleted: true, request: null });
  assert.ok(!(await exists(own)));
  assert.ok(await deletedAt(a, own));
});

test('thinking so while others are there only asks them', async () => {
  const answer = await ask(a, board, true);
  assert.equal(answer.deleted, false);
  assert.deepEqual(answer.request.votes, [a]);
});

test('alone, neither an open request nor a wait is in the way', async () => {
  const pair = await boardOf(a, b);
  const { request } = await ask(a, pair);
  await vote(b, request, false);
  await leave(b, pair);
  assert.equal((await ask(a, pair, true)).deleted, true);

  const other = await boardOf(a, b);
  await ask(a, other);
  await leave(a, other);
  assert.ok(await exists(other));
  assert.equal((await ask(b, other, true)).deleted, true);
});

// --- What goes, and what stays ------------------------------------------------

const eraseAll = async (on, ...users) => {
  const { request } = await ask(users[0], on);
  let answer;
  for (const user of users.slice(1)) answer = await vote(user, request);
  assert.equal(answer.deleted, true);
};

/** Tables with a board_id, and how many rows each has for [on]. */
const rowsOf = async (on) => {
  const tables = await db.sql(
    `select c.table_name as name
     from information_schema.columns c
     join information_schema.tables t using (table_schema, table_name)
     where c.table_schema = 'public' and c.column_name = 'board_id'
       and t.table_type = 'BASE TABLE'
     order by 1`,
  );
  const counts = {};
  for (const { name } of tables) {
    const [{ n }] = await db.sql(
      `select count(*)::int as n from public.${name} where board_id = $1`,
      [on.id],
    );
    counts[name] = n;
  }
  return counts;
};

test('every row of the board is gone, whatever its table', async () => {
  // A challenge has nearly all of them.
  const game = await db.createChallenge(a, { mode: 'versus' });
  await db.join(b, game, { order: 1 });
  const round = await db.round(a, game);
  await db.challenge(a, 'vote_challenge_candidate', round.id, round.candidates[0].id);
  await db.challenge(a, 'start_challenge_round', round.id);
  await db.saveRoundStrokes(a, round, 2);
  await db.saveRoundStrokes(b, round, 2);
  await db.setRemaining(round, -10);
  const revealed = (await db.challenge(a, 'reveal_challenge_round', round.id)).round;
  const mine = revealed.drawings.find((d) => d.author_id === a);
  await db.challenge(b, 'give_challenge_badge', round.id, mine.id, 'funny');
  await db.as(a, 'select * from public.vote_finish($1)', [game.id]);
  await db.publish(a, game, { round, drawing: mine });

  const { request } = await ask(a, game);
  const before = await rowsOf(game);
  for (const table of [
    'board_deletion_requests', 'board_deletion_votes', 'board_finish_votes',
    'board_members', 'board_strokes', 'challenge_badges', 'challenge_ballots',
    'challenge_candidates', 'challenge_drawings', 'challenge_rounds', 'posts',
  ]) {
    assert.ok(before[table] > 0, table);
  }

  assert.equal((await vote(b, request)).deleted, true);
  const { deleted_boards: tombstone, ...rest } = await rowsOf(game);
  assert.equal(tombstone, 1);
  for (const [table, n] of Object.entries(rest)) assert.equal(n, 0, table);
  // Nothing of other boards.
  assert.equal((await rowsOf(board)).board_members, 3);
});

test('a scrapbook goes with its items, and its files are listed at once', async () => {
  await db.sql(`delete from public.board_item_deletions`);
  const book = await db.createBoard(a, { type: 'scrapbook' });
  await db.join(b, book, { order: 1 });
  const first = await db.addImage(a, book);
  const second = await db.addImage(b, book);
  await db.upsertItem(b, book, textItem());
  // Uploaded a moment ago, and its item was never added.
  const loose = await db.upload(b, `${book.id}/${crypto.randomUUID()}.webp`);
  const other = await db.createBoard(a, { type: 'scrapbook' });
  const kept = await db.addImage(a, other);
  const waiting = await db.upload(a, `${other.id}/${crypto.randomUUID()}.jpg`);

  const listed = async () =>
    (await db.asService('select public.media_cleanup_batch() as name')).map((r) => r.name);
  assert.deepEqual(await listed(), []);
  await eraseAll(book, a, b);

  assert.equal((await rowsOf(book)).board_items, 0);
  assert.deepEqual(
    (await listed()).sort(),
    [first.payload.path, second.payload.path, loose].sort(),
  );
  assert.ok(!(await listed()).includes(kept.payload.path));
  assert.ok(!(await listed()).includes(waiting));

  // Nobody can read them meanwhile, or add more.
  assert.deepEqual(await db.readFile(b, first.payload.path), []);
  await refused(db.upload(b, `${book.id}/${crypto.randomUUID()}.jpg`));
});

test('its posts go with credits, reactions and notices; other posts stay', async () => {
  const [left, fan] = [await newUser(), await newUser()];
  const shared = await db.createBoard(a);
  await db.join(b, shared, { order: 1 });
  await db.join(left, shared, { order: 2 });
  for (const user of [a, b, left]) await db.saveStrokes(user, shared, 1);
  // Someone who drew in it and is not asked: they are no member any more.
  await leave(left, shared);
  await db.finish(shared);
  const post = await db.publish(a, shared, { showName: true });
  await db.as(fan, `select public.set_post_reaction($1, 'love', true)`, [post]);
  const other = await db.publish(a, await db.finishedBoard(a));
  await db.as(fan, `select public.set_post_reaction($1, 'love', true)`, [other]);

  const parts = async (id) => {
    const counts = [];
    for (const table of ['post_credits', 'post_reactions', 'post_notices']) {
      const [{ n }] = await db.sql(
        `select count(*)::int as n from public.${table} where post_id = $1`,
        [id],
      );
      counts.push(n);
    }
    return counts;
  };
  assert.deepEqual(await parts(post), [3, 1, 2]);
  await eraseAll(shared, a, b);

  assert.deepEqual(await parts(post), [0, 0, 0]);
  assert.deepEqual(await db.sql('select 1 from public.posts where id = $1', [post]), []);
  assert.deepEqual((await db.feed(null)).map((p) => p.id), [other]);
  assert.deepEqual(await call(left, 'my_posts'), []);
  assert.deepEqual(await parts(other), [1, 1, 0]);
  await fails(call(fan, 'get_post_strokes', post), 'post_not_found');
});

test('reports of its posts survive, for moderators only', async () => {
  const fan = await newUser();
  const shared = await db.finishedBoard(a, b);
  const post = await db.publish(a, shared);
  await db.report(fan, post, 'hateful');
  const reports = () =>
    db.sql('select * from public.post_reports where post_id = $1', [post]);
  const before = await reports();
  await eraseAll(shared, a, b);
  assert.equal(before.length, 1);
  assert.deepEqual(await reports(), before);
  await refused(db.as(fan, 'select * from public.post_reports'));
  await fails(db.report(b, post), 'post_not_found');
  // Moderating what is left still works.
  await db.asService('select * from public.moderation_queue');
});

test('so do those of a board that goes with an account', async () => {
  const [author, fan] = [await newUser(), await newUser()];
  const post = await db.publish(author, await db.finishedBoard(author));
  await db.report(fan, post);
  await call(author, 'delete_my_account');
  const [report] = await db.sql(
    `select p.id as post, r.reason from public.post_reports r
     left join public.posts p on p.id = r.post_id where r.post_id = $1`,
    [post],
  );
  assert.deepEqual(report, { post: null, reason: 'spam' });
});

test('the tombstone is an id and a time, readable for who knows the id', async () => {
  assert.equal(await deletedAt(a), null);
  await eraseAll(board, a, b, c);
  const [row] = await db.sql('select * from public.deleted_boards where board_id = $1', [
    board.id,
  ]);
  assert.deepEqual(Object.keys(row).sort(), ['board_id', 'deleted_at']);
  assert.ok(await deletedAt(b));
  assert.equal(await deletedAt(b, { id: crypto.randomUUID() }), null);
});

// --- A deleted board is refused everywhere -------------------------------------

test('by every function of a board or a round', async () => {
  const game = await db.createChallenge(a);
  await db.join(b, game, { order: 1 });
  const round = await db.round(a, game);
  const { request } = await ask(a, game);
  await vote(b, request);

  const id = `'${game.id}'`;
  const other = `'${b}'`;
  const any = `'${crypto.randomUUID()}'`;
  const strokes = `'${JSON.stringify(penStrokes(1))}'`;
  const calls = {
    cancel_finish_vote: id,
    delete_board_item: `${id}, ${any}`,
    get_board_deletion: id,
    get_board_idea: id,
    get_board_invites: id,
    get_board_items: id,
    get_board_members: id,
    get_board_posts: id,
    get_board_strokes: id,
    get_challenge_history: id,
    get_challenge_state: id,
    hide_board: id,
    invite_friend: `${id}, ${other}`,
    leave_board: id,
    next_challenge_round: `${id}, 1`,
    promote_member: `${id}, ${other}`,
    publish_work: id,
    remove_member: `${id}, ${other}`,
    reorder_board_item: `${id}, ${any}, 'front'`,
    request_board_deletion: `${id}, true`,
    save_strokes: `${id}, ${strokes}`,
    unhide_board: id,
    upsert_board_item: `${id}, '${JSON.stringify(textItem())}'`,
    voice_access: id,
    voice_kick_access: `${id}, ${other}`,
    vote_finish: id,
  };
  const r = `'${round.id}'`;
  const roundCalls = {
    add_challenge_candidate: `${r}, ${any}`,
    get_round_strokes: r,
    give_challenge_badge: `${r}, ${any}, 'funny'`,
    reveal_challenge_round: r,
    save_round_strokes: `${r}, ${strokes}`,
    set_challenge_options: `${r}, 'team', 5`,
    set_challenge_ready: `${r}, true`,
    start_challenge_round: r,
    vote_challenge_candidate: `${r}, ${any}`,
    vote_challenge_extension: r,
  };
  for (const [name, params] of Object.entries({ ...calls, ...roundCalls })) {
    for (const user of [a, b]) {
      await assert.rejects(
        db.as(user, `select * from public.${name}(${params})`),
        { message: 'not_a_member', code: 'P0001' },
        name,
      );
    }
  }
  await fails(vote(a, request), 'not_a_member');

  // These answer instead of raising: the policies use them.
  for (const [name, params] of [
    ['is_board_member', id],
    ['is_board_admin', id],
    ['round_strokes_public', r],
  ]) {
    const [row] = await db.as(a, `select public.${name}(${params}) as ok`);
    assert.equal(row.ok, false, name);
  }

  // Nothing that takes a board or a round was forgotten above.
  const known = [
    ...Object.keys({ ...calls, ...roundCalls }),
    'board_deleted_at', 'is_board_admin', 'is_board_member', 'round_strokes_public',
  ].sort();
  const all = await db.sql(
    `select p.proname as name
     from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and p.proargnames && array['p_board_id', 'p_round_id']
       and has_function_privilege('authenticated', p.oid, 'execute')
     order by 1`,
  );
  assert.deepEqual(all.map((f) => f.name), known);
});

test('by its code, by the lists and by every table', async () => {
  await eraseAll(board, a, b, c);
  const answer = await call(a, 'join_board_by_code', board.code);
  assert.equal(answer.message, 'board_not_found');
  assert.deepEqual(await db.as(a, 'select * from public.my_boards()'), []);
  for (const table of ['boards', 'board_strokes', 'board_items', 'board_finish_votes']) {
    assert.deepEqual(await db.as(a, `select 1 from public.${table}`), [], table);
  }
});

test('by the policies of the live channel', async () => {
  await db.sql(`select set_config('realtime.topic', $1, false)`, [`board:${board.id}`]);
  try {
    const send = (user) =>
      db.as(
        user,
        `insert into realtime.messages (topic, extension, payload)
         values ($1, 'broadcast', '{}')`,
        [`board:${board.id}`],
      );
    const receive = (user) => db.as(user, 'select id from realtime.messages');
    await send(a);
    assert.equal((await receive(b)).length, 1);

    await eraseAll(board, a, b, c);
    for (const user of [a, b, c]) {
      await refused(send(user));
      assert.deepEqual(await receive(user), []);
    }
  } finally {
    await db.sql(`select set_config('realtime.topic', '', false)`);
  }
});

// --- The lists ------------------------------------------------------------------

test('the lists say when a request is open and whether one has answered', async () => {
  const over = await db.finishedBoard(a, b);
  const flags = async (user, list, on) => {
    const row = (await db.as(user, `select * from public.${list}()`)).find(
      (r) => r.id === on.id,
    );
    return [row.deletion_pending, row.deletion_voted];
  };
  for (const [list, on] of [['my_boards', board], ['my_finished_boards', over]]) {
    assert.deepEqual(await flags(a, list, on), [false, false]);
    const { request } = await ask(a, on);
    assert.deepEqual(await flags(a, list, on), [true, true]);
    assert.deepEqual(await flags(b, list, on), [true, false]);
    await vote(b, request, false);
    assert.deepEqual(await flags(a, list, on), [false, false]);
    await ask(b, on);
    await passes('7 days', on);
    assert.deepEqual(await flags(b, list, on), [false, false]);
  }
});

// --- Who may do what --------------------------------------------------------------

test('requests are for members only', async () => {
  const stranger = await newUser();
  const { request } = await ask(a);
  await fails(read(stranger), 'not_a_member');
  await fails(ask(stranger), 'not_a_member');
  await fails(ask(stranger, board, true), 'not_a_member');
  await fails(vote(stranger, request), 'not_a_member');
  await fails(vote(stranger, request, false), 'not_a_member');
  await fails(vote(a, { id: crypto.randomUUID() }), 'not_a_member');
  await fails(vote(a, { id: null }), 'not_a_member');
  await leave(b);
  await fails(read(b), 'not_a_member');
  assert.equal((await read(a)).request.id, request.id);
});

test('nobody reads or writes the tables directly', async () => {
  await ask(a);
  for (const table of ['board_deletion_requests', 'board_deletion_votes', 'deleted_boards']) {
    for (const statement of [
      `select * from public.${table}`,
      `delete from public.${table}`,
      `update public.${table} set board_id = board_id`,
      `insert into public.${table} (board_id) values ('${board.id}')`,
    ]) {
      await refused(db.as(a, statement));
      await refused(db.asGuest(statement));
    }
  }
});

test('guests can call none of it, and users none of the internals', async () => {
  const id = `'${board.id}'`;
  for (const call of [
    `request_board_deletion(${id})`,
    `vote_board_deletion(${id}, true)`,
    `get_board_deletion(${id})`,
    `board_deleted_at(${id})`,
  ]) {
    await refused(db.asGuest(`select public.${call}`));
  }
  for (const call of [
    `erase_board(${id})`,
    `erase_board_if_agreed(${id})`,
    `open_board_deletion(${id})`,
    `board_deletion_json(${id})`,
    'board_deletion_period()',
    'board_deletion_cooldown()',
    'expire_inactive_boards()',
  ]) {
    await refused(db.as(a, `select public.${call}`));
    await refused(db.asGuest(`select public.${call}`));
  }
  assert.ok(await exists());
});

test('every new function has a fixed search path', async () => {
  const loose = await db.sql(
    `select p.proname from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and not coalesce(p.proconfig, '{}') @> array['search_path=""']`,
  );
  assert.deepEqual(loose, []);
});
