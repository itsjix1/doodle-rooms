import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let user, username;
let userCount = 0;

const newUser = () => db.signUp(`writer_${++userCount}`);
const change = (userId, name) =>
  db.as(userId, 'select public.change_username($1)', [name]);
const setLanguage = (userId, language) =>
  db.as(userId, 'select public.set_language($1)', [language]);
const profile = async (userId) =>
  (
    await db.sql(
      `select username, display_name, username_changed_at, language
       from public.profiles where id = $1`,
      [userId],
    )
  )[0];
/** Moves the last change of the username [ago] (an interval) into the past. */
const changedAgo = (userId, ago) =>
  db.sql(
    'update public.profiles set username_changed_at = now() - $2::interval where id = $1',
    [userId, ago],
  );
const fails = (promise, code, detail) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    if (detail !== undefined) assert.match(`${error.detail}`, detail);
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());
beforeEach(async () => {
  user = await newUser();
  username = `writer_${userCount}`;
});

test('the first change is free, the next one takes 30 days', async () => {
  assert.equal((await profile(user)).username_changed_at, null);
  await change(user, `first_${userCount}`);
  const changed = await profile(user);
  assert.equal(changed.username, `first_${userCount}`);
  assert.ok(Math.abs(Date.now() - changed.username_changed_at) < 60_000);

  // 30 days are 2592000 seconds.
  await fails(change(user, `second_${userCount}`), 'username_cooldown', /^(2592000|25919\d\d)$/);
  await changedAgo(user, '29 days 23 hours 59 minutes');
  await fails(change(user, `second_${userCount}`), 'username_cooldown', /^\d{1,2}$/);
  assert.equal((await profile(user)).username, `first_${userCount}`);

  await changedAgo(user, '30 days');
  await change(user, `second_${userCount}`);
  assert.equal((await profile(user)).username, `second_${userCount}`);
  await fails(change(user, `third_${userCount}`), 'username_cooldown');
});

test('names are taken whatever their case', async () => {
  const other = await newUser();
  for (const name of [username, username.toUpperCase(), ` ${username} `]) {
    await fails(change(other, name), 'username_taken');
  }
  // A refused change does not start the wait.
  assert.equal((await profile(other)).username_changed_at, null);
  await change(other, `Free_${userCount}`);
  assert.equal((await profile(other)).username, `free_${userCount}`);
  // The old name is free again.
  await change(user, `writer_${userCount}`);
});

test('the format is that of the sign-up', async () => {
  for (const name of [null, '', 'ab', 'a'.repeat(21), 'with space', 'a-b-c', 'سارة_١', 'a.b.c']) {
    await fails(change(user, name), 'invalid_username');
  }
  assert.equal((await profile(user)).username, username);
});

test('changing to the current name does nothing', async () => {
  await change(user, username.toUpperCase());
  assert.equal((await profile(user)).username_changed_at, null);
  await change(user, `once_${userCount}`);
  // A retry after a lost answer.
  await change(user, `once_${userCount}`);
});

test('nobody changes the username of someone else, or their own directly', async () => {
  const other = await newUser();
  const before = await profile(other);
  await change(user, `mine_${userCount}`);
  assert.deepEqual(await profile(other), before);

  for (const values of [
    `username = 'direct_name'`,
    'username_changed_at = null',
    `language = 'en'`,
  ]) {
    for (const id of [user, other]) {
      const text = `update public.profiles set ${values} where id = '${id}'`;
      await refused(db.as(user, text));
      await refused(db.asGuest(text));
    }
  }
});

test('guests and users without a profile cannot edit anything', async () => {
  await refused(db.asGuest(`select public.change_username('guest_name')`));
  await refused(db.asGuest(`select public.set_language('en')`));
  await refused(db.asGuest('select public.username_cooldown()'));
  await refused(db.as(user, 'select public.username_cooldown()'));

  const [google] = await db.sql(
    `insert into auth.users (email, raw_app_meta_data)
     values ('new@example.com', '{"provider": "google"}') returning id`,
  );
  await fails(change(google.id, 'google_name'), 'profile_required');
  await fails(setLanguage(google.id, 'en'), 'profile_required');
});

test('the display name can be changed any time, within its rules', async () => {
  const rename = (userId, target, name) =>
    db.as(
      userId,
      'update public.profiles set display_name = $2 where id = $1 returning id',
      [target, name],
    );
  for (const name of ['Mona', 'منى', '🎨'.repeat(30)]) {
    assert.equal((await rename(user, user, name)).length, 1);
    assert.equal((await profile(user)).display_name, name);
  }
  for (const name of ['', '   ', 'a'.repeat(31)]) {
    await assert.rejects(rename(user, user, name), { code: '23514' });
  }
  // Row level security: someone else's profile is not there.
  const other = await newUser();
  assert.deepEqual(await rename(user, other, 'Hacked'), []);
  assert.notEqual((await profile(other)).display_name, 'Hacked');
});

test('the language is remembered for its user', async () => {
  const other = await newUser();
  assert.equal((await profile(user)).language, null);
  await setLanguage(user, 'en');
  await setLanguage(user, 'ar');
  await setLanguage(user, 'en');
  assert.equal((await profile(user)).language, 'en');
  assert.equal((await profile(other)).language, null);
  for (const language of [null, '', 'fr', 'EN']) {
    await fails(setLanguage(user, language), 'invalid_language');
  }
});
