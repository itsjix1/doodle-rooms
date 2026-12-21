import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;
let admin, member, board;

const newUser = () => db.signUp(`talk_${++userCount}`);
const access = (userId, boardId = board.id) =>
  db.as(userId, 'select * from public.voice_access($1)', [boardId]);
const close = (status, ago) =>
  db.sql(
    `update public.boards
     set status = $2, finished_at = now() - $3::interval where id = $1`,
    [board.id, status, ago],
  );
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

test('members of a live board get voice', async () => {
  await access(admin);
  await access(member);
});

test('members still get voice right after they finish the board', async () => {
  await db.as(admin, 'select * from public.vote_finish($1)', [board.id]);
  await db.as(member, 'select * from public.vote_finish($1)', [board.id]);
  await access(admin);
  await access(member);
});

test('for an hour', async () => {
  await close('finished', '59 minutes');
  await access(member);
  await close('finished', '61 minutes');
  await refuses(access(member), 'board_closed');
});

test('not after the board expired, however recently', async () => {
  await close('expired', '0 minutes');
  await refuses(access(member), 'board_closed');
});

test('not on an inactive board that is not marked expired yet', async () => {
  await db.sql(
    `update public.boards
     set last_activity_at = now() - interval '8 days' where id = $1`,
    [board.id],
  );
  await refuses(access(member), 'board_closed');
});

test('a finished board is still for its members only', async () => {
  const stranger = await newUser();
  await close('finished', '1 minute');
  await refuses(access(stranger), 'not_a_member');
  await db.as(admin, 'select public.remove_member($1, $2)', [
    board.id,
    member,
  ]);
  await refuses(access(member), 'not_a_member');
});

test('a finished public board has no voice either', async () => {
  await db.sql(
    `update public.boards set visibility = 'public' where id = $1`,
    [board.id],
  );
  await close('finished', '1 minute');
  await refuses(access(member), 'voice_not_available');
});

test('the limit of 20 tokens a minute holds after the finish', async () => {
  await close('finished', '1 minute');
  for (let i = 0; i < 20; i++) await access(member);
  await refuses(access(member), 'rate_limited');
});

test('guests cannot call it, and nobody calls the helper', async () => {
  await assert.rejects(
    db.asGuest('select * from public.voice_access($1)', [board.id]),
    /permission denied/,
  );
  await assert.rejects(
    db.as(member, 'select public.voice_after_finish()'),
    /permission denied/,
  );
});
