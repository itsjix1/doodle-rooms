import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`joiner_${++userCount}`);

/** What the API answers: the body and the status the function asked for. */
const join = async (userId, code) => {
  const [row] = await db.as(
    userId,
    `select body, current_setting('response.status', true) as status
     from (select public.join_board_by_code($1) as body offset 0) r`,
    [code],
  );
  return { status: Number(row.status || 200), body: row.body };
};

const wrongCode = 'ZZZZZZ';

const failTimes = async (userId, times) => {
  for (let i = 0; i < times; i++) {
    assert.equal((await join(userId, wrongCode)).body.message, 'board_not_found');
  }
};

const attempts = async (userId) =>
  (
    await db.sql(
      'select count(*)::int as n from public.board_join_attempts where user_id = $1',
      [userId],
    )
  )[0].n;

/** Moves the user's attempts into the past. */
const age = (userId, interval) =>
  db.sql(
    `update public.board_join_attempts
     set attempted_at = attempted_at - $2::interval where user_id = $1`,
    [userId, interval],
  );

const tooMany = (error) => {
  assert.equal(error.message, 'too_many_attempts');
  assert.equal(error.code, 'P0001');
  return true;
};

test('a wrong code answers like a raised error and is recorded', async () => {
  const user = await newUser();
  assert.deepEqual(await join(user, wrongCode), {
    status: 400,
    body: { code: 'P0001', message: 'board_not_found', details: null, hint: null },
  });
  assert.equal(await attempts(user), 1);
});

test('joining returns the board and does not count', async () => {
  const board = await db.createBoard(await newUser());
  const user = await newUser();
  // The second time, the user is already a member.
  for (let i = 0; i < 12; i++) {
    const { status, body } = await join(user, ` ${board.code.toLowerCase()} `);
    assert.equal(status, 200);
    assert.equal(body.id, board.id);
    assert.equal(body.code, board.code);
    assert.equal(body.status, 'active');
  }
  assert.equal(await attempts(user), 0);
});

test('the 11th attempt is refused, even with the right code', async () => {
  const board = await db.createBoard(await newUser());
  const user = await newUser();
  await failTimes(user, 10);

  await assert.rejects(join(user, wrongCode), tooMany);
  await assert.rejects(join(user, board.code), (error) => {
    tooMany(error);
    const seconds = Number(error.detail);
    assert.ok(seconds > 590 && seconds <= 600, `waits ${error.detail}`);
    return true;
  });
  // Refused calls do not make the wait longer.
  assert.equal(await attempts(user), 10);
});

test('a join in between does not reset the count', async () => {
  const board = await db.createBoard(await newUser());
  const user = await newUser();
  await failTimes(user, 9);
  assert.equal((await join(user, board.code)).status, 200);
  await failTimes(user, 1);
  await assert.rejects(join(user, wrongCode), tooMany);
});

test('the limit ends when the attempts leave the window', async () => {
  const board = await db.createBoard(await newUser());
  const user = await newUser();
  await failTimes(user, 1);
  await age(user, '6 minutes');
  await failTimes(user, 9);

  await assert.rejects(join(user, board.code), (error) => {
    tooMany(error);
    // Until the oldest attempt is 10 minutes old.
    const seconds = Number(error.detail);
    assert.ok(seconds > 230 && seconds <= 240, `waits ${error.detail}`);
    return true;
  });

  await age(user, '4 minutes');
  // Nine attempts are left in the window: one more is allowed.
  await failTimes(user, 1);
  await assert.rejects(join(user, board.code), tooMany);

  await age(user, '10 minutes');
  assert.equal((await join(user, board.code)).status, 200);
});

test('the limit is per user', async () => {
  const [blocked, other] = [await newUser(), await newUser()];
  await failTimes(blocked, 10);
  await assert.rejects(join(blocked, wrongCode), tooMany);
  await failTimes(other, 1);
});

test('full and closed boards count too', async () => {
  const owner = await newUser();
  const full = await db.createBoard(owner, { maxPlayers: 2 });
  await db.join(await newUser(), full, { order: 1 });
  const closed = await db.createBoard(owner);
  await db.sql(
    `update public.boards set status = 'expired', finished_at = now() where id = $1`,
    [closed.id],
  );

  const user = await newUser();
  assert.equal((await join(user, full.code)).body.message, 'board_full');
  assert.equal((await join(user, closed.code)).body.message, 'board_closed');
  assert.equal(await attempts(user), 2);
});

test('clients cannot read or change the attempts', async () => {
  const user = await newUser();
  await failTimes(user, 1);
  for (const query of [
    'select * from public.board_join_attempts',
    'delete from public.board_join_attempts',
    'insert into public.board_join_attempts (user_id) values (auth.uid())',
    'select public.expire_inactive_boards()',
  ]) {
    await assert.rejects(db.as(user, query), /permission denied/, query);
  }
  await assert.rejects(
    db.asGuest('select public.join_board_by_code($1)', [wrongCode]),
    /permission denied/,
  );
  const [{ relrowsecurity }] = await db.sql(
    `select relrowsecurity from pg_class
     where oid = 'public.board_join_attempts'::regclass`,
  );
  assert.equal(relrowsecurity, true);
});

test('the hourly job forgets attempts older than a day', async () => {
  const [old, recent] = [await newUser(), await newUser()];
  await failTimes(old, 2);
  await age(old, '25 hours');
  await failTimes(recent, 1);
  await age(recent, '23 hours');

  await db.sql('select public.expire_inactive_boards()');
  assert.equal(await attempts(old), 0);
  assert.equal(await attempts(recent), 1);
});

test('attempts go with the account', async () => {
  const user = await newUser();
  await failTimes(user, 1);
  await db.as(user, 'select public.delete_my_account()');
  assert.equal(await attempts(user), 0);
});
