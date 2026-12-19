import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;
let admin, member, board;

const newUser = () => db.signUp(`voice_${++userCount}`);
const kick = (userId, target, boardId = board.id) =>
  db.as(userId, 'select public.voice_kick_access($1, $2)', [boardId, target]);
const remove = (target) =>
  db.as(admin, 'select public.remove_member($1, $2)', [board.id, target]);
const refuses = (promise, code) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    return true;
  });

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

beforeEach(async () => {
  admin = await newUser();
  member = await newUser();
  board = await db.createBoard(admin);
  await db.join(member, board, { order: 1 });
});

test('an admin may kick someone they removed', async () => {
  await remove(member);
  await kick(admin, member);
});

test('a current member cannot be kicked, nor the admin themselves', async () => {
  await refuses(kick(admin, member), 'still_a_member');
  await refuses(kick(admin, admin), 'still_a_member');
});

test('other members and the removed member may not kick', async () => {
  const other = await newUser();
  await db.join(other, board, { order: 2 });
  await remove(member);
  await refuses(kick(other, member), 'not_admin');
  await refuses(kick(member, other), 'not_a_member');
});

test('an admin of another board may not kick here', async () => {
  const stranger = await newUser();
  await db.createBoard(stranger);
  await remove(member);
  await refuses(kick(stranger, member), 'not_a_member');
  await refuses(
    kick(stranger, member, '00000000-0000-4000-8000-000000000000'),
    'not_a_member',
  );
});

test('works on a board that just closed', async () => {
  await remove(member);
  await db.sql(
    `update public.boards set status = 'finished', finished_at = now() where id = $1`,
    [board.id],
  );
  await kick(admin, member);
});

test('shares the limit of 20 requests a minute with the tokens', async () => {
  await remove(member);
  for (let i = 0; i < 10; i++) await kick(admin, member);
  for (let i = 0; i < 10; i++) {
    await db.as(admin, 'select * from public.voice_access($1)', [board.id]);
  }
  await refuses(kick(admin, member), 'rate_limited');
  await db.sql(
    `update public.voice_token_requests
     set requested_at = requested_at - interval '61 seconds' where user_id = $1`,
    [admin],
  );
  await kick(admin, member);
});

test('guests cannot call it', async () => {
  await assert.rejects(
    db.asGuest('select public.voice_kick_access($1, $2)', [board.id, member]),
    /permission denied/,
  );
});
