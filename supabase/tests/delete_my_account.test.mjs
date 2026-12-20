import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`user_${++userCount}`);
const deleteAccount = (userId) => db.as(userId, 'select public.delete_my_account()');

const boardRow = async (board) =>
  (await db.sql('select * from public.boards where id = $1', [board.id]))[0];

/** Roles of a board's members by user id. */
const roles = async (board) =>
  Object.fromEntries(
    (
      await db.sql(
        'select user_id, role from public.board_members where board_id = $1',
        [board.id],
      )
    ).map((m) => [m.user_id, m.role]),
  );

const count = async (from, userId) =>
  (await db.sql(`select count(*)::int as n from ${from} = $1`, [userId]))[0].n;

test('deletes the auth user, identities, profile and own data', async () => {
  const user = await newUser();
  const other = await newUser();
  const board = await db.createBoard(user);
  await db.join(other, board, { order: 1 });
  await db.as(user, 'select * from public.voice_access($1)', [board.id]);

  await deleteAccount(user);

  for (const from of [
    'auth.users where id',
    'auth.identities where user_id',
    'public.profiles where id',
    'public.board_members where user_id',
    'public.board_finish_votes where user_id',
    'public.voice_token_requests where user_id',
    'public.boards where owner_id',
    'public.board_strokes where author_id',
  ]) {
    assert.equal(await count(from, user), 0, from);
  }
  assert.equal(await count('public.profiles where id', other), 1);
});

test('the username can be used again', async () => {
  const user = await db.signUp('reusable');
  await deleteAccount(user);
  const [row] = await db.asGuest(
    `select public.is_username_available('reusable') as free`,
  );
  assert.equal(row.free, true);
});

test('hands a board to the member who joined first and makes them admin', async () => {
  const [owner, second, third] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(third, board, { order: 2 });
  await db.join(second, board, { order: 1 });

  await deleteAccount(owner);

  const row = await boardRow(board);
  assert.equal(row.owner_id, second);
  assert.equal(row.status, 'active');
  assert.deepEqual(await roles(board), { [second]: 'admin', [third]: 'member' });
});

test('prefers a remaining admin over a member who joined earlier', async () => {
  const [owner, member, admin] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(member, board, { order: 1 });
  await db.join(admin, board, { order: 2 });
  await db.as(owner, 'select public.promote_member($1, $2)', [board.id, admin]);

  await deleteAccount(owner);

  assert.equal((await boardRow(board)).owner_id, admin);
  assert.deepEqual(await roles(board), { [member]: 'member', [admin]: 'admin' });
});

test('strokes stay on shared boards without an author', async () => {
  const [owner, friend] = [await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(friend, board, { order: 1 });
  await db.saveStrokes(owner, board, 3);
  await db.saveStrokes(friend, board, 2);

  await deleteAccount(owner);

  const strokes = await db.as(
    friend,
    'select * from public.get_board_strokes($1)',
    [board.id],
  );
  assert.deepEqual(
    strokes.map((s) => s.author_id),
    [null, null, null, friend, friend],
  );
  // The board still works for the new owner.
  await db.saveStrokes(friend, board, 1);
  assert.equal((await boardRow(board)).stroke_count, 6);
});

test('deletes boards without other members, with their strokes', async () => {
  const user = await newUser();
  const board = await db.createBoard(user);
  await db.saveStrokes(user, board, 2);

  await deleteAccount(user);

  assert.equal(await boardRow(board), undefined);
  assert.equal(await count('public.board_strokes where board_id', board.id), 0);
});

test('finished boards stay for the other members', async () => {
  const [owner, friend] = [await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(friend, board, { order: 1 });
  await db.as(owner, 'select * from public.vote_finish($1)', [board.id]);
  await db.as(friend, 'select * from public.vote_finish($1)', [board.id]);

  await deleteAccount(owner);

  const finished = await db.as(friend, 'select * from public.my_finished_boards()');
  assert.deepEqual(finished.map((b) => [b.id, b.owner_id]), [[board.id, friend]]);
});

test('a board owned but left earlier is handed over too', async () => {
  const [owner, friend] = [await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(friend, board, { order: 1 });
  await db.as(owner, 'select public.leave_board($1)', [board.id]);

  await deleteAccount(owner);

  assert.equal((await boardRow(board)).owner_id, friend);
});

test('a board owned by someone who left goes when its last member does', async () => {
  const [owner, last] = [await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(last, board, { order: 1 });
  await db.as(owner, 'select public.leave_board($1)', [board.id]);

  await deleteAccount(last);

  assert.equal(await boardRow(board), undefined);
  assert.equal(await count('public.profiles where id', owner), 1);
});

test('a plain member leaves: owner unchanged, their vote is gone', async () => {
  const [owner, a, b] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(owner);
  await db.join(a, board, { order: 1 });
  await db.join(b, board, { order: 2 });
  await db.as(a, 'select * from public.vote_finish($1)', [board.id]);

  await deleteAccount(a);

  const row = await boardRow(board);
  assert.equal(row.owner_id, owner);
  assert.equal(row.status, 'active');
  assert.deepEqual(await roles(board), { [owner]: 'admin', [b]: 'member' });
  assert.equal(await count('public.board_finish_votes where board_id', board.id), 0);
});

test('works for an account without a profile', async () => {
  const [user] = await db.sql(
    `insert into auth.users (email, raw_app_meta_data)
     values ('google@example.com', '{"provider": "google"}') returning id`,
  );
  await deleteAccount(user.id);
  assert.equal(await count('auth.users where id', user.id), 0);
});

test('a second call reports not_authenticated', async () => {
  const user = await newUser();
  await deleteAccount(user);
  await assert.rejects(deleteAccount(user), { message: 'not_authenticated', code: 'P0001' });
});

test('guests cannot call it', async () => {
  await assert.rejects(db.asGuest('select public.delete_my_account()'), {
    code: '42501',
  });
});

test('both owners of each other\'s boards can delete one after the other', async () => {
  const [a, b] = [await newUser(), await newUser()];
  const boardA = await db.createBoard(a);
  const boardB = await db.createBoard(b);
  await db.join(b, boardA, { order: 1 });
  await db.join(a, boardB, { order: 1 });

  await deleteAccount(a);
  assert.equal((await boardRow(boardA)).owner_id, b);
  await deleteAccount(b);

  assert.equal(await boardRow(boardA), undefined);
  assert.equal(await boardRow(boardB), undefined);
});

// --- Community -------------------------------------------------------------

const postStatus = async (id) =>
  (await db.sql('select status from public.posts where id = $1', [id]))[0]?.status;
const inFeed = async (id) => (await db.feed(null)).find((p) => p.id === id);

test('posts they published are withdrawn and stay out', async () => {
  const [user, friend] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(user, friend);
  const post = await db.publish(user, board, { showName: true });

  await deleteAccount(user);

  assert.equal(await postStatus(post), 'withdrawn');
  assert.equal(await inFeed(post), undefined);
  await assert.rejects(db.publish(friend, board), { message: 'work_withdrawn' });
});

test('on posts of others their credit goes and their strokes stay', async () => {
  const [user, friend] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(user, friend);
  const post = await db.publish(friend, board);
  await db.as(user, 'select public.set_post_name_shown($1, true)', [post]);

  await deleteAccount(user);

  assert.deepEqual((await inFeed(post)).credits, [{ name: null, me: false }]);
  const strokes = await db.asGuest('select * from public.get_post_strokes($1)', [post]);
  assert.equal(strokes.length, 2);
  assert.equal(await count('public.post_credits where user_id', user), 0);
  assert.equal(await count('public.post_notices where user_id', user), 0);
});

test('a board without members stays while a post of someone else shows it', async () => {
  const [user, friend] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(user, friend);
  const post = await db.publish(friend, board);
  await db.as(friend, 'select public.leave_board($1)', [board.id]);

  await deleteAccount(user);

  assert.equal((await boardRow(board)).owner_id, friend);
  assert.ok(await inFeed(post));

  // It goes with the one who published it.
  await deleteAccount(friend);
  assert.equal(await boardRow(board), undefined);
  assert.equal(await postStatus(post), undefined);
});

test('a withdrawn post does not keep a board without members', async () => {
  const [user, friend] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(user, friend);
  const post = await db.publish(friend, board);
  await db.as(user, 'select public.withdraw_post($1)', [post]);
  await db.as(friend, 'select public.leave_board($1)', [board.id]);

  await deleteAccount(user);

  assert.equal(await boardRow(board), undefined);
});

test('reactions go, reports stay without a reporter', async () => {
  const [author, user, other] = [await newUser(), await newUser(), await newUser()];
  const post = await db.publish(author, await db.finishedBoard(author));
  for (const reaction of ['love', 'cute']) {
    await db.as(user, 'select public.set_post_reaction($1, $2, true)', [post, reaction]);
  }
  await db.as(other, `select public.set_post_reaction($1, 'love', true)`, [post]);
  await db.report(user, post, 'spam');

  await deleteAccount(user);

  const shown = await inFeed(post);
  assert.equal(shown.reaction_count, 1);
  assert.deepEqual(shown.reactions, { love: 1, creative: 0, funny: 0, cute: 0 });
  assert.deepEqual(
    await db.sql(
      'select reporter_id, reason from public.post_reports where post_id = $1',
      [post],
    ),
    [{ reporter_id: null, reason: 'spam' }],
  );
  assert.equal(await count('public.post_hidden_by_user where user_id', user), 0);
});
