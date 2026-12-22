import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`invited_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, { message: code, code: 'P0001' });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const invite = (from, board, to) => db.call(from, 'invite_friend', board.id, to);
const invites = (user) => db.call(user, 'my_board_invites');
const sentTo = (user, board) => db.call(user, 'get_board_invites', board.id);
const accept = async (user, id) =>
  (await db.as(user, 'select * from public.accept_board_invite($1)', [id]))[0];
const isMember = async (user, board) =>
  (
    await db.sql('select 1 from public.board_members where board_id = $1 and user_id = $2', [
      board.id, user,
    ])
  ).length === 1;
const remove = (admin, board, user) => db.call(admin, 'remove_member', board.id, user);
const counts = async (user) => (await db.call(user, 'friend_counts')).invites;

/** An admin and a friend of theirs, and a board without the friend. */
const start = async (options) => {
  const [admin, friend] = [await newUser(), await newUser()];
  await db.befriend(admin, friend);
  return { admin, friend, board: await db.createBoard(admin, options) };
};

test('a friend sees the invite and joins with it', async () => {
  const { admin, friend, board } = await start();
  await invite(admin, board, friend);
  const [got] = await invites(friend);
  assert.deepEqual(Object.keys(got).sort(), [
    'from', 'id', 'max_players', 'member_count', 'title', 'type',
  ]);
  assert.deepEqual(
    [got.title, got.type, got.member_count, got.max_players, got.from.user_id],
    ['Board', 'free', 1, 4, admin],
  );
  // No code: the invite is for them alone.
  assert.ok(!JSON.stringify(got).includes(board.code));
  assert.equal(await counts(friend), 1);
  assert.deepEqual(await sentTo(admin, board), [friend]);

  const joined = await accept(friend, got.id);
  assert.equal(joined.id, board.id);
  assert.equal(joined.code, board.code);
  assert.ok(await isMember(friend, board));
  assert.deepEqual(await invites(friend), []);
  assert.deepEqual(await sentTo(admin, board), []);
  await fails(accept(friend, got.id), 'invite_not_found');
});

test('any member can invite, but only friends and only to their own boards', async () => {
  const { admin, friend, board } = await start();
  const [member, stranger] = [await newUser(), await newUser()];
  await fails(invite(member, board, friend), 'not_a_member');
  await db.join(member, board, { order: 1 });
  await fails(invite(member, board, friend), 'not_friends');
  await fails(invite(admin, board, stranger), 'not_friends');
  await fails(invite(admin, board, crypto.randomUUID()), 'not_friends');
  await fails(invite(admin, board, admin), 'not_friends');
  await db.befriend(member, friend);
  await invite(member, board, friend);
  await invite(admin, board, friend);
  assert.equal((await invites(friend)).length, 2);
  // Joining with one ends the other.
  await accept(friend, (await invites(friend))[0].id);
  assert.deepEqual(await invites(friend), []);
  await fails(invite(member, board, friend), 'already_member');
});

test('private live boards only', async () => {
  const { admin, friend, board } = await start({ visibility: 'public' });
  await fails(invite(admin, board, friend), 'invite_private_only');
  for (const type of ['free', 'scrapbook']) {
    await invite(admin, await db.createBoard(admin, { type }), friend);
  }
  await invite(admin, await db.createChallenge(admin), friend);
  assert.equal((await invites(friend)).length, 3);
  const over = await db.createBoard(admin);
  await db.finish(over);
  await fails(invite(admin, over, friend), 'board_closed');
});

test('an invite ends with the board', async () => {
  const { admin, friend, board } = await start();
  await invite(admin, board, friend);
  const [{ id }] = await invites(friend);
  await db.sql(
    `update public.boards set last_activity_at = now() - interval '8 days' where id = $1`,
    [board.id],
  );
  assert.deepEqual(await invites(friend), []);
  assert.equal(await counts(friend), 0);
  await fails(accept(friend, id), 'board_closed');
  await db.sql('update public.boards set last_activity_at = now() where id = $1', [board.id]);
  await db.finish(board);
  await fails(accept(friend, id), 'board_closed');
  assert.deepEqual(await invites(friend), []);
  await db.sql('delete from public.boards where id = $1', [board.id]);
  await fails(accept(friend, id), 'invite_not_found');
});

test('or after 7 days, and can be sent again then', async () => {
  const { admin, friend, board } = await start();
  await invite(admin, board, friend);
  const [{ id }] = await invites(friend);
  const age = (interval) =>
    db.sql('update public.board_invites set created_at = created_at - $1::interval', [interval]);
  await age('6 days 23 hours');
  assert.equal((await invites(friend)).length, 1);
  await age('2 hours');
  assert.deepEqual(await invites(friend), []);
  assert.deepEqual(await sentTo(admin, board), []);
  await fails(accept(friend, id), 'invite_not_found');
  await invite(admin, board, friend);
  assert.equal((await invites(friend)).length, 1);

  await age('8 days');
  await db.sql('select public.expire_inactive_boards()');
  assert.deepEqual(await db.sql('select 1 from public.board_invites'), []);
});

test('seats are checked when inviting and again when accepting', async () => {
  const { admin, friend, board } = await start({ maxPlayers: 2 });
  await invite(admin, board, friend);
  const other = await newUser();
  await db.join(other, board, { order: 1 });
  const [{ id, member_count: members }] = await invites(friend);
  assert.equal(members, 2);
  await fails(accept(friend, id), 'board_full');
  assert.equal(await isMember(friend, board), false);
  const late = await newUser();
  await db.befriend(admin, late);
  await fails(invite(admin, board, late), 'board_full');
  // A seat is free again: the invite still works.
  await db.call(other, 'leave_board', board.id);
  await accept(friend, id);
});

test('declining is silent, and inviting again does not bring it back', async () => {
  const { admin, friend, board } = await start();
  await invite(admin, board, friend);
  const [{ id }] = await invites(friend);
  await db.call(admin, 'decline_board_invite', id);
  assert.equal((await invites(friend)).length, 1);
  await db.call(friend, 'decline_board_invite', id);
  assert.deepEqual(await invites(friend), []);
  assert.deepEqual(await sentTo(admin, board), [friend]);
  await fails(accept(friend, id), 'invite_not_found');
  await invite(admin, board, friend);
  assert.deepEqual(await invites(friend), []);
});

test('nobody uses the invite of somebody else', async () => {
  const { admin, friend, board } = await start();
  await invite(admin, board, friend);
  const [{ id }] = await invites(friend);
  await fails(accept(await newUser(), id), 'invite_not_found');
  await fails(accept(admin, id), 'invite_not_found');
  await fails(sentTo(friend, board), 'not_a_member');
});

test('it ends when the one who sent it is gone from the board', async () => {
  const { admin, friend, board } = await start();
  const other = await newUser();
  await db.join(other, board, { order: 1 });
  await invite(admin, board, friend);
  const [{ id }] = await invites(friend);
  await db.call(admin, 'leave_board', board.id);
  assert.deepEqual(await invites(friend), []);
  await fails(accept(friend, id), 'invite_not_found');
});

test('and with the friendship or a block, both ways', async () => {
  for (const end of [
    (a, b) => db.call(a, 'remove_friend', b),
    (a, b) => db.call(b, 'remove_friend', a),
    (a, b) => db.call(a, 'block_user', b),
    (a, b) => db.call(b, 'block_user', a),
  ]) {
    const { admin, friend, board } = await start();
    const theirs = await db.createBoard(friend);
    await invite(admin, board, friend);
    await invite(friend, theirs, admin);
    const [{ id }] = await invites(friend);
    await end(admin, friend);
    assert.deepEqual([await invites(admin), await invites(friend)], [[], []]);
    await fails(accept(friend, id), 'invite_not_found');
    await fails(invite(admin, board, friend), 'not_friends');
  }
});

// --- Removed members ------------------------------------------------------------

test('only an admin can invite somebody back who was removed', async () => {
  const { admin, friend, board } = await start();
  const member = await newUser();
  await db.befriend(member, friend);
  await db.join(member, board, { order: 1 });
  await invite(member, board, friend);
  await accept(friend, (await invites(friend))[0].id);
  await remove(admin, board, friend);

  await fails(invite(member, board, friend), 'removed_by_admin');
  await invite(admin, board, friend);
  const [{ id }] = await invites(friend);
  await accept(friend, id);

  // Back on the board, it is forgotten: leaving is not being removed.
  await db.call(friend, 'leave_board', board.id);
  await invite(member, board, friend);
  assert.equal((await invites(friend)).length, 1);
});

test('invites from before the removal are over', async () => {
  const { admin, friend, board } = await start();
  const member = await newUser();
  await db.befriend(member, friend);
  await db.join(member, board, { order: 1 });
  await db.join(friend, board, { order: 2 });
  // As if it had been sent just before they joined with the code.
  await db.sql(
    'insert into public.board_invites (board_id, inviter_id, invitee_id) values ($1, $2, $3)',
    [board.id, member, friend],
  );
  await remove(admin, board, friend);
  assert.deepEqual(await db.sql('select 1 from public.board_invites where board_id = $1', [board.id]), []);
});

test('the invite of an admin who is none any more does not count', async () => {
  const { admin, friend, board } = await start();
  const second = await newUser();
  await db.join(second, board, { order: 1 });
  await db.join(friend, board, { order: 2 });
  await remove(admin, board, friend);
  await invite(admin, board, friend);
  const [{ id }] = await invites(friend);
  await db.sql(`update public.board_members set role = 'member' where board_id = $1 and user_id = $2`, [board.id, admin]);
  assert.deepEqual(await invites(friend), []);
  await fails(accept(friend, id), 'invite_not_found');
});

test('the code still works for somebody who was removed', async () => {
  const { admin, friend, board } = await start();
  await db.join(friend, board, { order: 1 });
  await remove(admin, board, friend);
  assert.equal((await db.call(friend, 'join_board_by_code', board.code)).id, board.id);
  assert.deepEqual(await db.sql('select 1 from public.board_removals where board_id = $1', [board.id]), []);
});

// --- Access -----------------------------------------------------------------------

test('nobody reaches the tables or the helper, and guests nothing', async () => {
  const user = await newUser();
  for (const table of ['board_invites', 'board_removals']) {
    for (const call of [
      `select * from public.${table}`,
      `delete from public.${table}`,
      `insert into public.${table} default values`,
    ]) {
      await refused(db.as(user, call));
      await refused(db.asGuest(call));
    }
  }
  for (const helper of ['invite_is_open(null)', 'board_invite_period()', 'expire_inactive_boards()']) {
    await refused(db.as(user, `select public.${helper}`));
    await refused(db.asGuest(`select public.${helper}`));
  }
  await refused(db.as(user, `select public.add_board_member(null, '${user}')`));
  for (const call of [
    `invite_friend('${user}', '${user}')`, `get_board_invites('${user}')`,
    'my_board_invites()', `accept_board_invite('${user}')`,
    `decline_board_invite('${user}')`,
  ]) {
    await refused(db.asGuest(`select public.${call}`));
  }
});

test('invites and removals go with the account of either side', async () => {
  const { admin, friend, board } = await start();
  await db.join(friend, board, { order: 1 });
  await remove(admin, board, friend);
  await invite(admin, board, friend);
  await invite(friend, await db.createBoard(friend), admin);
  await db.call(friend, 'delete_my_account');
  for (const [table, where] of [
    ['board_invites', 'inviter_id = $1 or invitee_id = $1'],
    ['board_removals', 'user_id = $1'],
  ]) {
    assert.deepEqual(await db.sql(`select 1 from public.${table} where ${where}`, [friend]), []);
  }
});
