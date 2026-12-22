import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`friend_${++userCount}`);
const users = async (n) => {
  const ids = [];
  for (let i = 0; i < n; i++) ids.push(await newUser());
  return ids;
};
const nameOf = async (id) =>
  (await db.sql('select username from public.profiles where id = $1', [id]))[0].username;
const fails = (promise, code, detail) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    if (detail) assert.match(`${error.detail}`, detail);
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

/** What the API answers: the body and the status the function asked for. */
const askName = async (userId, username) => {
  const [row] = await db.as(
    userId,
    `select body, current_setting('response.status', true) as status
     from (select public.request_friend_by_username($1) as body offset 0) r`,
    [username],
  );
  return { status: Number(row.status || 200), body: row.body };
};
const ask = async (from, to) => (await askName(from, await nameOf(to))).body;
const requested = { state: 'requested' };
const unavailable = {
  status: 400,
  body: { code: 'P0001', message: 'user_unavailable', details: null, hint: null },
};
const list = async (user, key) => (await db.friendsOf(user))[key];
const ids = async (user, key) => (await list(user, key)).map((p) => p.user_id);
const answer = async (user, from, accept) => {
  const request = (await list(user, 'received')).find((r) => r.user_id === from);
  await db.call(user, 'answer_friend_request', request.id, accept);
};
const areFriends = async (a, b) => {
  const [one, two] = [(await ids(a, 'friends')).includes(b), (await ids(b, 'friends')).includes(a)];
  assert.equal(one, two);
  return one;
};
const lookups = async (user) =>
  (await db.sql('select count(*)::int as n from public.username_lookups where user_id = $1', [user]))[0].n;
const shareBoard = async (a, b, options) => {
  const board = await db.createBoard(a, options);
  await db.join(b, board, { order: 1 });
  return board;
};

// --- Asking ---------------------------------------------------------------------

test('a request by username is accepted, and both are friends', async () => {
  const [a, b] = await users(2);
  assert.deepEqual(await askName(a, ` ${(await nameOf(b)).toUpperCase()} `), {
    status: 200,
    body: requested,
  });
  assert.equal(await areFriends(a, b), false);

  const [got] = await list(b, 'received');
  assert.deepEqual(Object.keys(got).sort(), [
    'avatar_color', 'avatar_kind', 'avatar_preset', 'avatar_strokes', 'display_name',
    'equipped_frame', 'equipped_title', 'id', 'user_id', 'username',
  ]);
  assert.equal(got.user_id, a);
  // The sender only sees the username they typed.
  const [sent] = await list(a, 'sent');
  assert.deepEqual(sent, { id: got.id, user_id: b, username: await nameOf(b) });

  await answer(b, a, true);
  assert.equal(await areFriends(a, b), true);
  for (const user of [a, b]) {
    const mine = await db.friendsOf(user);
    assert.deepEqual([mine.received, mine.sent, mine.blocked], [[], [], []]);
  }
  // Nothing about when.
  const [friend] = await list(a, 'friends');
  assert.deepEqual(Object.keys(friend).sort(), [
    'avatar_color', 'avatar_kind', 'avatar_preset', 'avatar_strokes', 'display_name',
    'equipped_frame', 'equipped_title', 'user_id', 'username',
  ]);
  await fails(ask(a, b), 'already_friends');
  await fails(ask(b, a), 'already_friends');
});

test('only the exact username works', async () => {
  const [a, b] = await users(2);
  const name = await nameOf(b);
  for (const wrong of [name.slice(0, -1) + 'x', name.slice(0, 5), `${name}%`, '_______', '', null]) {
    assert.deepEqual(await askName(a, wrong), unavailable, `${wrong}`);
  }
  assert.deepEqual(await list(b, 'received'), []);
  await fails(ask(a, a), 'cannot_add_self');
});

test('asking twice is one request', async () => {
  const [a, b] = await users(2);
  assert.deepEqual(await ask(a, b), requested);
  assert.deepEqual(await ask(a, b), requested);
  assert.equal((await list(b, 'received')).length, 1);
  assert.equal((await list(a, 'sent')).length, 1);
});

test('asking somebody who asked is a yes', async () => {
  const [a, b] = await users(2);
  await ask(a, b);
  assert.deepEqual(await ask(b, a), { state: 'friends' });
  assert.equal(await areFriends(a, b), true);
  assert.deepEqual([await list(a, 'sent'), await list(b, 'received')], [[], []]);
});

test('members of a shared board can be asked, also when it is over', async () => {
  const [a, b, stranger] = await users(3);
  const board = await shareBoard(a, b);
  await fails(db.call(a, 'request_friend', stranger), 'user_unavailable');
  await fails(db.call(a, 'request_friend', crypto.randomUUID()), 'user_unavailable');
  await fails(db.call(a, 'request_friend', null), 'user_unavailable');
  await fails(db.call(a, 'request_friend', a), 'cannot_add_self');
  await db.finish(board);
  assert.deepEqual(await db.call(a, 'request_friend', b), requested);
  assert.deepEqual(await db.call(b, 'request_friend', a), { state: 'friends' });
});

test('a request can be taken back, by its sender only', async () => {
  const [a, b, c] = await users(3);
  await ask(a, b);
  const [{ id }] = await list(a, 'sent');
  for (const other of [b, c]) await db.call(other, 'cancel_friend_request', id);
  assert.equal((await list(b, 'received')).length, 1);
  await db.call(a, 'cancel_friend_request', id);
  await db.call(a, 'cancel_friend_request', id);
  assert.deepEqual([await list(a, 'sent'), await list(b, 'received')], [[], []]);
  await fails(db.call(b, 'answer_friend_request', id, true), 'request_not_found');
  // It was not declined: asking again arrives.
  await ask(a, b);
  assert.deepEqual(await ids(b, 'received'), [a]);
});

test('only the one who was asked answers, and once', async () => {
  const [a, b, c] = await users(3);
  await ask(a, b);
  const [{ id }] = await list(b, 'received');
  for (const other of [a, c]) {
    await fails(db.call(other, 'answer_friend_request', id, true), 'request_not_found');
  }
  await fails(db.call(b, 'answer_friend_request', crypto.randomUUID(), true), 'request_not_found');
  await db.call(b, 'answer_friend_request', id, true);
  await fails(db.call(b, 'answer_friend_request', id, false), 'request_not_found');
  assert.equal(await areFriends(a, b), true);
});

// --- Declining ------------------------------------------------------------------

test('declining is silent', async () => {
  const [a, b, c] = await users(3);
  await ask(a, b);
  await ask(a, c);
  const before = await db.friendsOf(a);
  await answer(b, a, false);
  // For the sender, it looks like the request nobody answered.
  assert.deepEqual(await db.friendsOf(a), before);
  assert.deepEqual(await list(b, 'received'), []);
  assert.deepEqual(await db.call(b, 'friend_counts'), { requests: 0, invites: 0 });
});

test('after a no nothing arrives for 30 days, and nobody says so', async () => {
  const [a, b] = await users(2);
  await ask(a, b);
  await answer(b, a, false);
  const again = async () => {
    const { id } = (await list(a, 'sent'))[0];
    await db.call(a, 'cancel_friend_request', id);
    assert.deepEqual(await askName(a, await nameOf(b)), { status: 200, body: requested });
    assert.deepEqual(await ids(a, 'sent'), [b]);
  };
  const age = (interval) =>
    db.sql(
      `update public.friend_requests
       set created_at = created_at - $2::interval, declined_at = declined_at - $2::interval
       where sender_id = $1`,
      [a, interval],
    );
  // Asking again and again does not make it longer, nor shorter.
  await again();
  assert.deepEqual(await list(b, 'received'), []);
  await age('29 days 23 hours');
  await again();
  assert.deepEqual(await list(b, 'received'), []);
  await age('2 hours');
  // Also without taking it back first.
  assert.deepEqual(await ask(a, b), requested);
  assert.deepEqual(await ids(b, 'received'), [a]);
  assert.equal((await list(a, 'sent')).length, 1);
});

test('the one who said no can still ask', async () => {
  const [a, b] = await users(2);
  await ask(a, b);
  await answer(b, a, false);
  assert.deepEqual(await ask(b, a), { state: 'friends' });
  // And it is no longer held against the other one.
  await db.call(b, 'remove_friend', a);
  await ask(a, b);
  assert.deepEqual(await ids(b, 'received'), [a]);
});

// --- Limits -----------------------------------------------------------------------

test('20 requests a day, also those taken back', async () => {
  const [a, ...others] = await users(23);
  for (const other of others.slice(0, 20)) assert.deepEqual(await ask(a, other), requested);
  await db.call(a, 'cancel_friend_request', (await list(a, 'sent'))[0].id);
  await fails(ask(a, others[20]), 'request_limit', /^\d+$/);
  await shareBoard(others[20], a);
  await fails(db.call(a, 'request_friend', others[20]), 'request_limit');
  // One that is open already, and saying yes, are no new requests.
  assert.deepEqual(await ask(a, others[0]), requested);
  await ask(others[21], a);
  assert.deepEqual(await ask(a, others[21]), { state: 'friends' });

  await db.sql(
    `update public.friend_requests set created_at = created_at - interval '24 hours' where sender_id = $1`,
    [a],
  );
  assert.deepEqual(await ask(a, others[20]), requested);
});

test('30 usernames that do not work within an hour', async () => {
  const [a, b] = await users(2);
  for (let i = 0; i < 30; i++) {
    assert.deepEqual(await askName(a, `nobody_${i}`), unavailable);
  }
  assert.equal(await lookups(a), 30);
  // Then not even the right one, and it is not counted.
  await fails(askName(a, await nameOf(b)), 'too_many_lookups', /^(35\d\d|3600)$/);
  assert.equal(await lookups(a), 30);
  // Somebody else can go on, and so can the member list.
  assert.deepEqual(await askName(b, 'nobody'), unavailable);
  await shareBoard(a, b);
  assert.deepEqual(await db.call(a, 'request_friend', b), requested);

  await db.sql(
    `update public.username_lookups set attempted_at = attempted_at - interval '1 hour' where user_id = $1`,
    [a],
  );
  assert.deepEqual(await ask(a, b), requested);
  assert.equal(await lookups(a), 30, 'one that works does not count');
});

test('200 friends, for both sides', async () => {
  const [a, b, c] = await users(3);
  // Friends without going through sign-up two hundred times.
  await db.sql(
    `insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data)
     select gen_random_uuid(), 'crowd' || i || '@example.com', '{"provider": "email"}',
            jsonb_build_object('username', 'crowd_' || i, 'display_name', 'crowd', 'birth_date', '2000-01-01')
     from generate_series(1, 200) i`,
  );
  await db.sql(
    `insert into public.friendships
     select least(p.id, $1), greatest(p.id, $1) from public.profiles p
     where p.username ~ '^crowd_' and p.username <> 'crowd_200'`,
    [a],
  );
  assert.equal((await list(a, 'friends')).length, 199);
  await ask(b, a);
  await ask(c, a);
  await answer(a, b, true);
  assert.equal((await list(a, 'friends')).length, 200);

  const [{ id }] = await list(a, 'received');
  await fails(db.call(a, 'answer_friend_request', id, true), 'friend_limit');
  await fails(askName(a, 'crowd_200'), 'friend_limit');
  // Somebody can still ask; a request of theirs cannot be a yes, either.
  await db.call(a, 'answer_friend_request', id, false);
  const [d] = await users(1);
  await db.sql(
    'insert into public.friend_requests (sender_id, receiver_id) values ($1, $2)',
    [a, d],
  );
  await fails(ask(d, a), 'friend_limit_other');
  // One fewer, and there is room again.
  await db.call(a, 'remove_friend', b);
  assert.deepEqual(await ask(d, a), { state: 'friends' });
});

// --- Ending -----------------------------------------------------------------------

test('either side ends a friendship, and they can become friends again', async () => {
  const [a, b, c] = await users(3);
  await db.befriend(a, b);
  await db.call(c, 'remove_friend', a);
  assert.equal(await areFriends(a, b), true);
  await db.call(b, 'remove_friend', a);
  await db.call(b, 'remove_friend', a);
  assert.equal(await areFriends(a, b), false);
  await ask(a, b);
  await answer(b, a, true);
  assert.equal(await areFriends(a, b), true);
});

// --- Blocking ---------------------------------------------------------------------

test('a block ends the friendship and requests both ways', async () => {
  const [a, b, c] = await users(3);
  await db.befriend(a, b);
  await ask(c, a);
  await db.call(a, 'block_user', b);
  await db.call(a, 'block_user', c);
  await db.call(a, 'block_user', c);
  assert.equal(await areFriends(a, b), false);
  assert.deepEqual([await list(a, 'received'), await list(c, 'sent')], [[], []]);
  assert.deepEqual((await ids(a, 'blocked')).sort(), [b, c].sort());
  assert.deepEqual(Object.keys((await list(a, 'blocked'))[0]).sort(), [
    'display_name', 'user_id', 'username',
  ]);

  // The other direction: the one who asked blocks.
  const [d, e] = await users(2);
  await ask(d, e);
  await db.call(d, 'block_user', e);
  assert.deepEqual([await list(e, 'received'), await list(d, 'sent')], [[], []]);
});

test('to the blocked person the other one looks like nobody', async () => {
  const [a, b] = await users(2);
  const board = await shareBoard(a, b);
  await db.call(a, 'block_user', b);
  const nobody = await askName(b, 'no_such_user');
  assert.deepEqual(nobody, unavailable);
  assert.deepEqual(await askName(b, await nameOf(a)), nobody);
  // Both count for the limit, or that would tell.
  assert.equal(await lookups(b), 2);
  await fails(db.call(b, 'request_friend', a), 'user_unavailable');
  const mine = await db.friendsOf(b);
  assert.deepEqual(mine, { friends: [], received: [], sent: [], blocked: [] });
  // At the limit they are the same as well.
  for (let i = 0; i < 28; i++) await askName(b, 'no_such_user');
  await fails(askName(b, await nameOf(a)), 'too_many_lookups');
  await fails(askName(b, 'no_such_user'), 'too_many_lookups');

  // The board they share stays as it is.
  assert.equal(
    (await db.as(b, 'select * from public.get_board_members($1)', [board.id])).length,
    2,
  );
  assert.equal((await db.call(b, 'get_profile_showcase', a)).level, 1);
  await db.saveStrokes(b, board, 1);
});

test('who blocked somebody has to unblock them first', async () => {
  const [a, b] = await users(2);
  await shareBoard(a, b);
  await db.call(a, 'block_user', b);
  await fails(ask(a, b), 'user_blocked');
  await fails(db.call(a, 'request_friend', b), 'user_blocked');
  // Only their own block.
  await db.call(b, 'unblock_user', a);
  await fails(ask(a, b), 'user_blocked');
  await db.call(a, 'unblock_user', b);
  assert.equal(await areFriends(a, b), false);
  assert.deepEqual(await ask(b, a), requested);
});

test('with a block on each side, both have to go', async () => {
  const [a, b] = await users(2);
  await shareBoard(a, b);
  await db.call(a, 'block_user', b);
  await db.call(b, 'block_user', a);
  await db.call(a, 'unblock_user', b);
  assert.deepEqual(await askName(a, await nameOf(b)), unavailable);
  await db.call(b, 'unblock_user', a);
  assert.deepEqual(await ask(a, b), requested);
});

test('blocking and unblocking does not shorten the 30 days', async () => {
  const [a, b] = await users(2);
  await ask(a, b);
  await answer(b, a, false);
  await db.call(b, 'block_user', a);
  await db.call(b, 'unblock_user', a);
  assert.deepEqual(await ask(a, b), requested);
  assert.deepEqual(await list(b, 'received'), []);
});

test('only somebody one has met can be blocked', async () => {
  const [a, b] = await users(2);
  for (const id of [b, a, crypto.randomUUID(), null]) {
    await fails(db.call(a, 'block_user', id), 'user_unavailable');
  }
  await ask(b, a);
  await db.call(a, 'block_user', b);
});

// --- Quick match ------------------------------------------------------------------

test('quick match does not bring blocked people together, either way', async () => {
  const [host, blocked, other] = await users(3);
  await shareBoard(host, blocked);
  await shareBoard(host, other);
  const board = await db.createBoard(host, { visibility: 'public' });
  const match = (user) => db.as(user, 'select * from public.quick_match(true)');
  for (const [blocker, victim] of [[host, blocked], [blocked, host]]) {
    await db.call(blocker, 'block_user', victim);
    await fails(match(blocked), 'no_board_available');
    await fails(db.as(blocked, 'select * from public.quick_match()'), 'no_board_available');
    await db.call(blocker, 'unblock_user', victim);
  }

  // Also when the one they blocked is only a member there.
  await db.join(other, board, { order: 1 });
  await shareBoard(other, blocked);
  await db.call(other, 'block_user', blocked);
  await fails(match(blocked), 'no_board_available');
  // Another board is fine, and the code still works.
  const [third] = await users(1);
  const free = await db.createBoard(third, { visibility: 'public' });
  assert.equal((await match(blocked))[0].id, free.id);
  assert.equal((await db.call(blocked, 'join_board_by_code', board.code)).id, board.id);
  await db.sql(`update public.boards set status = 'expired', finished_at = now() where visibility = 'public'`);
});

// --- Access -------------------------------------------------------------------------

test('nobody reaches the tables or the helpers, and guests nothing', async () => {
  const [a, b] = await users(2);
  for (const table of ['friendships', 'friend_requests', 'user_blocks', 'username_lookups']) {
    for (const call of [
      `select * from public.${table}`,
      `delete from public.${table}`,
      `insert into public.${table} default values`,
    ]) {
      await refused(db.as(a, call));
      await refused(db.asGuest(call));
    }
  }
  for (const helper of [
    `are_friends('${a}', '${b}')`, `is_blocked_pair('${a}', '${b}')`,
    `share_a_board('${a}', '${b}')`, `friend_count('${a}')`,
    `lock_user_pair('${a}', '${b}')`, `add_friendship('${a}', '${b}')`,
    `place_friend_request('${a}', '${b}')`, 'person_json(null)',
    `board_has_blocked('${a}', '${b}')`, 'friend_limit()', 'friend_request_limit()',
    'friend_decline_period()', 'username_lookup_limit()',
  ]) {
    await refused(db.as(a, `select public.${helper}`));
    await refused(db.asGuest(`select public.${helper}`));
  }
  for (const call of [
    `request_friend_by_username('x')`, `request_friend('${a}')`,
    `answer_friend_request('${a}', true)`, `cancel_friend_request('${a}')`,
    `remove_friend('${a}')`, `block_user('${a}')`, `unblock_user('${a}')`,
    'my_friends()', 'friend_counts()',
  ]) {
    await refused(db.asGuest(`select public.${call}`));
  }
});

test('everything goes with the account of either side', async () => {
  const [a, b, c, d, e] = await users(5);
  await db.befriend(a, b);
  await ask(a, c);
  await ask(d, a);
  await answer(a, d, false);
  await shareBoard(a, e);
  await db.call(a, 'block_user', e);
  await askName(a, 'nobody_here');
  const rows = async () => {
    let n = 0;
    for (const [table, columns] of Object.entries({
      friendships: ['user_a', 'user_b'],
      friend_requests: ['sender_id', 'receiver_id'],
      user_blocks: ['blocker_id', 'blocked_id'],
      username_lookups: ['user_id'],
    })) {
      for (const column of columns) {
        const [row] = await db.sql(
          `select count(*)::int as n from public.${table} where ${column} = $1`, [a],
        );
        n += row.n;
      }
    }
    return n;
  };
  assert.equal(await rows(), 5);
  await db.call(a, 'delete_my_account');
  assert.equal(await rows(), 0);
  assert.deepEqual(await list(b, 'friends'), []);
  assert.deepEqual(await list(d, 'sent'), []);
});

test('the hourly job forgets what no limit needs any more', async () => {
  const [a, b, c] = await users(3);
  await ask(a, b);
  await answer(b, a, false);
  await db.call(a, 'cancel_friend_request', (await list(a, 'sent'))[0].id);
  await ask(a, c);
  await db.call(a, 'cancel_friend_request', (await list(a, 'sent'))[0].id);
  await askName(a, 'nobody_here');
  const left = async () =>
    (await db.sql('select receiver_id as id from public.friend_requests where sender_id = $1', [a]))
      .map((r) => r.id);
  const age = (interval) =>
    db.sql(
      `update public.friend_requests set created_at = created_at - $2::interval,
         closed_at = closed_at - $2::interval, declined_at = declined_at - $2::interval
       where sender_id = $1`,
      [a, interval],
    );
  await db.sql('select public.expire_inactive_boards()');
  assert.equal((await left()).length, 2);
  assert.equal(await lookups(a), 1);
  await age('2 days');
  await db.sql(`update public.username_lookups set attempted_at = attempted_at - interval '2 days'`);
  await db.sql('select public.expire_inactive_boards()');
  assert.deepEqual(await left(), [b]);
  assert.equal(await lookups(a), 0);
  await age('29 days');
  await db.sql('select public.expire_inactive_boards()');
  assert.deepEqual(await left(), []);
});
