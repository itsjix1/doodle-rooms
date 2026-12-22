import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;
let owner, member, board;

const newUser = () => db.signUp(`hider_${++userCount}`);
const hide = (userId, b = board) =>
  db.as(userId, 'select public.hide_board($1)', [b.id]);
const unhide = (userId, b = board) =>
  db.as(userId, 'select public.unhide_board($1)', [b.id]);
const finished = async (userId, ...params) => {
  const list = params.map((_, i) => `$${i + 1}`).join(', ');
  const rows = await db.as(
    userId,
    `select * from public.my_finished_boards(${list})`,
    params,
  );
  return rows.map((row) => row.id);
};
const live = async (userId) =>
  (await db.as(userId, 'select id from public.my_boards()')).map((row) => row.id);
const fails = (promise, code) =>
  assert.rejects(promise, { message: code, code: 'P0001' });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());
beforeEach(async () => {
  owner = await newUser();
  member = await newUser();
  board = await db.finishedBoard(owner, member);
});

test('a hidden board is gone from the list of that member only', async () => {
  await hide(member);
  assert.deepEqual(await finished(member), []);
  assert.deepEqual(await finished(owner), [board.id]);
});

test('nothing else changes, for anybody', async () => {
  const members = (user) =>
    db.as(user, 'select * from public.get_board_members($1)', [board.id]);
  const before = await members(owner);
  await hide(member);
  assert.deepEqual(await members(owner), before);
  // Still a member, who can open it.
  assert.deepEqual(await members(member), before);
  const strokes = 'select * from public.get_board_strokes($1)';
  assert.equal((await db.as(member, strokes, [board.id])).length, 2);
});

test('it can be put back, and both can be repeated', async () => {
  await hide(member);
  await hide(member);
  await unhide(member);
  assert.deepEqual(await finished(member), [board.id]);
  await unhide(member);
  assert.deepEqual(await finished(member), [board.id]);
});

test('a live board cannot be hidden', async () => {
  const open = await db.createBoard(owner);
  await fails(hide(owner, open), 'board_still_live');
  assert.deepEqual(await live(owner), [open.id]);
});

test('an expired or inactive one can', async () => {
  const expired = await db.createBoard(owner);
  await db.sql(
    `update public.boards set status = 'expired', finished_at = now() where id = $1`,
    [expired.id],
  );
  await hide(owner, expired);
  const inactive = await db.createBoard(owner);
  await db.sql(
    `update public.boards set last_activity_at = now() - interval '8 days' where id = $1`,
    [inactive.id],
  );
  await hide(owner, inactive);
});

test('hidden boards are left out of the active list too', async () => {
  // Cannot happen through hide_board().
  const open = await db.createBoard(owner);
  await db.sql(
    'update public.board_members set hidden_at = now() where board_id = $1',
    [open.id],
  );
  assert.deepEqual(await live(owner), []);
});

test('pages of finished boards skip hidden ones without a gap', async () => {
  const boards = [board];
  for (let i = 1; i <= 3; i++) {
    const next = await db.finishedBoard(owner);
    await db.sql(
      'update public.boards set finished_at = now() + make_interval(mins => $2) where id = $1',
      [next.id, i],
    );
    boards.unshift(next);
  }
  await hide(owner, boards[1]);
  assert.deepEqual(await finished(owner, 2), [boards[0].id, boards[2].id]);
  const [{ finished_at }] = await db.sql(
    'select finished_at::text from public.boards where id = $1',
    [boards[2].id],
  );
  assert.deepEqual(await finished(owner, 2, finished_at, boards[2].id), [board.id]);
});

test('only members can hide a board', async () => {
  const stranger = await newUser();
  for (const call of [hide, unhide]) {
    await fails(call(stranger), 'not_a_member');
    await fails(call(owner, { id: crypto.randomUUID() }), 'not_a_member');
    await refused(
      db.asGuest(`select public.${call === hide ? 'hide' : 'unhide'}_board($1)`, [board.id]),
    );
  }
});

test('nobody can read who hid it, or write it directly', async () => {
  await hide(member);
  for (const user of [owner, member]) {
    await refused(db.as(user, 'select hidden_at from public.board_members'));
    await refused(db.as(user, 'select * from public.board_members'));
    await refused(db.as(user, 'update public.board_members set hidden_at = null'));
  }
  // What was readable before still is.
  const rows = await db.as(
    owner,
    'select board_id, user_id, role, joined_at from public.board_members where board_id = $1',
    [board.id],
  );
  assert.equal(rows.length, 2);
});
