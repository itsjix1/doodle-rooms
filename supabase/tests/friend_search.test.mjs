import assert from 'node:assert/strict';
import { after, afterEach, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let me;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());
// Every test has its own people: the searches of one find nobody of another.
afterEach(async () => {
  await db.sql('delete from auth.users');
});

/** A user; [discoverable] true, false or null (not asked). */
const person = async (username, displayName = username, discoverable = true) => {
  const id = await db.signUp(username);
  await db.sql(
    'update public.profiles set display_name = $2, discoverable = $3 where id = $1',
    [id, displayName, discoverable],
  );
  return id;
};
const search = (userId, query) => db.call(userId, 'search_users', query);
const names = async (query, userId = me) =>
  (await search(userId, query)).map((p) => p.username);
const start = async () => {
  me = await person('searcher_me', 'Searcher', false);
  return me;
};
const only = async (query, userId = me) => {
  const found = await search(userId, query);
  assert.equal(found.length, 1, query);
  return found[0];
};
const fails = (promise, code, detail) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    if (detail) assert.match(`${error.detail}`, detail);
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });
const ask = async (from, username) =>
  (await db.call(from, 'request_friend_by_username', username)).state;
const answer = async (user, accept) => {
  const [request] = (await db.friendsOf(user)).received;
  await db.call(user, 'answer_friend_request', request.id, accept);
};
const times = async (user) =>
  (await db.sql(
    'select count(*)::int as n from public.friend_searches where user_id = $1', [user],
  ))[0].n;
const past = (user, count, age) =>
  db.sql(
    `insert into public.friend_searches (user_id, searched_at)
     select $1, now() - $3::interval from generate_series(1, $2)`,
    [user, count, age],
  );

// --- The setting --------------------------------------------------------------

test('nobody is asked yet at first, and only the function changes it', async () => {
  const id = await db.signUp('new_here');
  const mine = async () =>
    (await db.as(id, 'select discoverable from public.profiles'))[0].discoverable;
  assert.equal(await mine(), null);
  for (const answer of [true, false, true]) {
    await db.call(id, 'set_discoverable', answer);
    assert.equal(await mine(), answer);
  }
  await fails(db.call(id, 'set_discoverable', null), 'invalid_discoverable');
  await refused(db.as(id, 'update public.profiles set discoverable = false'));
  await refused(db.asGuest('select public.set_discoverable(true)'));
  assert.equal(await mine(), true);
  // A sign-up cannot bring an answer along.
  await db.sql(
    `insert into auth.users (email, raw_user_meta_data) values ('x@example.com', $1)`,
    [{ username: 'sneaky', display_name: 'S', birth_date: '2000-01-01', discoverable: true }],
  );
  const [row] = await db.sql(
    `select discoverable from public.profiles where username = 'sneaky'`,
  );
  assert.equal(row.discoverable, null);
});

test('it is about the caller only', async () => {
  const [a, b] = [await person('first_one', 'A', null), await person('other_one', 'B', null)];
  await db.call(a, 'set_discoverable', true);
  const rows = await db.sql('select id, discoverable from public.profiles');
  assert.equal(rows.find((r) => r.id === a).discoverable, true);
  assert.equal(rows.find((r) => r.id === b).discoverable, null);
  // And nobody reads it of somebody else.
  assert.equal((await db.as(b, 'select * from public.profiles')).length, 1);
  await start();
  assert.ok(!('discoverable' in (await only('first_one'))));
});

// --- Who is found ---------------------------------------------------------------

test('a result has what a friend sees, and the relation', async () => {
  await start();
  const laila = await person('laila_draws', 'Laila');
  await db.sql(
    `update public.profiles set equipped_frame = 'frame_sun', equipped_title = 'title_ink'
     where id = $1`,
    [laila],
  );
  assert.deepEqual(await only('laila'), {
    user_id: laila,
    username: 'laila_draws',
    display_name: 'Laila',
    avatar_color: '#B9AEF5',
    avatar_kind: 'none',
    avatar_preset: null,
    avatar_strokes: null,
    equipped_frame: 'frame_sun',
    equipped_title: 'title_ink',
    limited: false,
    state: 'none',
  });
});

test('who did not agree is found by the full username only, which is all one gets', async () => {
  await start();
  for (const discoverable of [null, false]) {
    const id = await person('omar_k', 'Omar Khalid', discoverable);
    for (const query of ['omar', 'omar_', 'mar_k', 'omar_kk', 'omar k', 'Omar Khalid', 'khalid']) {
      assert.deepEqual(await names(query), [], query);
    }
    for (const query of ['omar_k', ' @Omar_K ', 'OMAR_K']) {
      assert.deepEqual(await search(me, query), [
        { username: 'omar_k', limited: true, state: 'none' },
      ], query);
    }
    await db.sql('delete from auth.users where id = $1', [id]);
  }
});

test('their name is not given away by a request either', async () => {
  await start();
  const omar = await person('omar_k', 'Omar', false);
  await ask(me, 'omar_k');
  assert.deepEqual(await search(me, 'omar_k'), [
    { username: 'omar_k', limited: true, state: 'sent' },
  ]);
  assert.deepEqual(await names('omar'), []);
  await answer(omar, false);
  assert.deepEqual(await search(me, 'omar_k'), [
    { username: 'omar_k', limited: true, state: 'sent' },
  ]);
});

test('friends and who asked are found like the others', async () => {
  await start();
  const omar = await person('omar_k', 'Khalid', false);
  assert.equal(await ask(omar, 'searcher_me'), 'requested');
  const [request] = (await db.friendsOf(me)).received;
  for (const query of ['omar', 'khal', 'khalif']) {
    const found = await only(query);
    assert.deepEqual(
      [found.state, found.request_id, found.display_name, found.limited],
      ['received', request.id, 'Khalid', false],
      query,
    );
  }
  // To the one who asked, nothing changed about the other.
  assert.deepEqual(await search(omar, 'searcher'), []);

  await answer(me, true);
  const friend = await only('khal');
  assert.deepEqual([friend.state, friend.limited], ['friend', false]);
  assert.ok(!('request_id' in friend));
  assert.equal((await only('searcher', omar)).state, 'friend');

  await db.call(me, 'remove_friend', omar);
  assert.deepEqual(await names('khal'), []);
});

test('who asked and was declined is a stranger again', async () => {
  await start();
  const omar = await person('omar_k', 'Khalid', false);
  await ask(omar, 'searcher_me');
  await answer(me, false);
  assert.deepEqual(await names('khal'), []);
  assert.deepEqual(await search(me, 'omar_k'), [
    { username: 'omar_k', limited: true, state: 'none' },
  ]);
});

test('a declined request looks exactly like one that is open', async () => {
  await start();
  const [omar, laila] = [await person('omar_k'), await person('laila_k')];
  await ask(me, 'omar_k');
  await ask(me, 'laila_k');
  await answer(omar, false);
  const shape = (found) => ({ ...found, user_id: '', username: '', display_name: '' });
  const declined = await only('omar_k');
  const open = await only('laila_k');
  assert.deepEqual(shape(declined), shape(open));
  assert.equal(declined.state, 'sent');

  // Also after the 30 days, and for a request that did not arrive.
  await db.sql(`update public.friend_requests set declined_at = now() - interval '40 days'
                where receiver_id = $1`, [omar]);
  assert.equal((await only('omar_k')).state, 'sent');
  await db.sql(`update public.friend_requests set declined_at = now() where receiver_id = $1`, [omar]);
  const sent = (await db.friendsOf(me)).sent.find((r) => r.user_id === omar);
  await db.call(me, 'cancel_friend_request', sent.id);
  assert.equal((await only('omar_k')).state, 'none');
  await ask(me, 'omar_k');
  assert.deepEqual(shape(await only('omar_k')), shape(await only('laila_k')));
});

test('never the caller, nor somebody blocked, either way', async () => {
  await start();
  await db.call(me, 'set_discoverable', true);
  assert.deepEqual(await names('searcher_me'), []);
  const omar = await person('omar_k', 'Omar');
  await ask(me, 'omar_k');
  await db.call(me, 'block_user', omar);
  for (const query of ['omar_k', 'omar', 'omer']) {
    assert.deepEqual(await names(query), [], query);
  }
  for (const query of ['searcher_me', 'search', 'sercher']) {
    assert.deepEqual(await names(query, omar), [], query);
  }
  // The same when they did not agree to be found.
  await db.sql('update public.profiles set discoverable = false');
  assert.deepEqual(await names('omar_k'), []);
  assert.deepEqual(await names('searcher_me', omar), []);
});

// --- What matches ---------------------------------------------------------------

test('the order: username, its start, a word of the name, inside, similar', async () => {
  await start();
  await person('alix', 'Alix');
  await person('samalex', 'Sam');
  await person('sam_a', 'Sam Alex');
  await person('alexa_draws', 'Alexa');
  await person('alex_m', 'M');
  await person('alex', 'Somebody');
  await person('nobody_else', 'Nobody');
  assert.deepEqual(await names('Alex'), [
    'alex', 'alex_m', 'alexa_draws', 'sam_a', 'samalex', 'alix',
  ]);
});

test('within a step the closer comes first, then the shorter, then the alphabet', async () => {
  await start();
  await person('noor_b', 'X');
  await person('noor_a', 'X');
  await person('noor_with_more', 'X');
  await person('q_two', 'Noor');
  await person('q_1', 'Noor');
  assert.deepEqual(await names('noor'), [
    'noor_a', 'noor_b', 'noor_with_more', 'q_1', 'q_two',
  ]);
});

test('ten at most, and the best ones', async () => {
  await start();
  for (let i = 0; i < 12; i++) await person(`x${i}_mona`, 'X');
  await person('mona', 'X', false);
  const found = await names('mona');
  assert.equal(found.length, 10);
  assert.equal(found[0], 'mona');
});

test('an underscore, a percent sign and a backslash are what they are', async () => {
  await start();
  await person('ab_cd', 'One');
  await person('abxcd', 'Two');
  await person('pct', '100% real');
  await person('slash', 'a\\b');
  assert.equal((await names('ab_cd'))[0], 'ab_cd');
  assert.deepEqual(await names('b_'), ['ab_cd']);
  assert.deepEqual(await names('0%'), ['pct']);
  assert.deepEqual(await names('a\\'), ['slash']);
  for (const query of ['%%', '__', '\\\\', '%_']) {
    assert.deepEqual(await names(query), [], query);
  }
});

test('two characters at least and 40 at most, without spaces and an @', async () => {
  await start();
  await person('sam_a', 'Sam Alex');
  for (const query of ['', ' ', 'a', '@a', ' @ s ', '@', null, 'a'.repeat(41)]) {
    assert.deepEqual(await search(me, query), [], String(query));
  }
  assert.equal(await times(me), 0);
  for (const query of ['sa', '@sa', ' @ sam   ALEX ', 'sam\talex']) {
    assert.deepEqual(await names(query), ['sam_a'], query);
  }
  assert.deepEqual(await names('a'.repeat(40)), []);
  assert.equal(await times(me), 5);
});

test('case and the Arabic variants do not matter', async () => {
  await start();
  await person('u_ahmad', 'أَحْمَد');
  await person('u_sara', 'ســارة');
  await person('u_layla', 'ليلى');
  await person('u_emily', 'ÉMILIE');
  for (const [query, username] of [
    ['احمد', 'u_ahmad'], ['أحمد', 'u_ahmad'], ['إحمد', 'u_ahmad'], ['آحمد', 'u_ahmad'],
    // The hamza as a mark of its own.
    ['ا\u0654حمد', 'u_ahmad'],
    ['ساره', 'u_sara'], ['سارة', 'u_sara'], ['سَارَةُ', 'u_sara'],
    ['ليلي', 'u_layla'], ['ليلى', 'u_layla'], ['لي', 'u_layla'],
    ['émilie', 'u_emily'],
  ]) {
    assert.deepEqual(await names(query), [username], query);
  }
  // Marks alone are nothing to search for: they would match everybody.
  for (const query of ['ــ', '\u064E\u064F', 'ا\u064E']) {
    assert.deepEqual(await names(query), [], query);
  }
});

test('similar spellings, by one letter or two', async () => {
  await start();
  await person('alix');
  assert.deepEqual(await names('alex'), ['alix']);
  // Below the threshold of pg_trgm, so this is the edit distance.
  const [{ s }] = await db.sql(`select extensions.similarity('alex', 'alix') as s`);
  assert.ok(s < 0.3);
  assert.deepEqual(await names('alux'), ['alix']);
  assert.deepEqual(await names('olex'), []);
  // Two characters find what has them, and nothing similar.
  assert.deepEqual(await names('ax'), []);
  assert.deepEqual(await names('al'), ['alix']);

  await person('u_moh', 'محمود');
  await person('u_two', 'Omar Khaled');
  assert.deepEqual(await names('محمد'), ['u_moh']);
  assert.deepEqual(await names('khalid'), ['u_two']);
  assert.deepEqual(await names('khulid'), ['u_two']);
  assert.deepEqual(await names('zzulid'), []);
});

test('the spelling rule counts letters, by the length of the text', async () => {
  const like = async (name, query) =>
    (await db.sql('select public.is_spelled_like($1, $2) as y', [name, query]))[0].y;
  assert.equal(await like('ax', 'ay'), false);
  assert.equal(await like('bxc', 'byc'), true);
  assert.equal(await like('abcde', 'axcye'), false);
  assert.equal(await like('abcdef', 'axcyef'), true);
  assert.equal(await like('abcdef', 'axcyez'), false);
});

test('a name that was changed is found by the new one', async () => {
  await start();
  const id = await person('u_name', 'Before');
  // The way the app does it, with the privileges of the user.
  await db.as(id, `update public.profiles set display_name = 'زهرة' where id = $1`, [id]);
  assert.deepEqual(await names('before'), []);
  assert.deepEqual(await names('زهره'), ['u_name']);
});

test('the indexes are on what the search compares', async () => {
  const indexes = await db.sql(
    `select indexname as name, indexdef as def from pg_indexes
     where tablename = 'profiles' and indexname like '%search%' order by 1`,
  );
  assert.equal(indexes.length, 2);
  assert.match(indexes[0].def, /gin \(search_text\(display_name\)|gin \(public\.search_text\(display_name\)/);
  assert.match(indexes[1].def, /gin \(username/);
  await db.sql(
    `insert into auth.users (email, raw_user_meta_data)
     select 'many' || i || '@example.com', jsonb_build_object(
       'username', 'many_' || i, 'display_name', 'Many ' || i, 'birth_date', '2000-01-01')
     from generate_series(1, 3000) i`,
  );
  await db.sql('analyze public.profiles');
  // In a small table reading all of it can be cheaper: this is about whether the
  // indexes fit the search.
  const scans = ['enable_seqscan', 'enable_indexonlyscan'];
  for (const scan of scans) await db.sql(`set ${scan} = off`);
  for (const [column, index] of [
    ['username', 'profiles_username_search_idx'],
    ['public.search_text(display_name)', 'profiles_display_name_search_idx'],
  ]) {
    const plan = await db.sql(
      `explain select 1 from public.profiles where ${column} like '%2999%'`,
    );
    assert.ok(JSON.stringify(plan).includes(index), column);
  }
  for (const scan of scans) await db.sql(`reset ${scan}`);
  const [schemas] = await db.sql(
    `select array_agg(n.nspname::text) as names from pg_extension e
     join pg_namespace n on n.oid = e.extnamespace
     where e.extname in ('pg_trgm', 'fuzzystrmatch')`,
  );
  assert.deepEqual(schemas.names, ['extensions', 'extensions']);
});

// --- Limits and access ------------------------------------------------------------

test('60 searches a minute, and only the time is kept', async () => {
  await start();
  const other = await person('other_one');
  await past(me, 59, '20 seconds');
  await names('laila');
  await fails(search(me, 'laila'), 'too_many_searches', /^(39|40)$/);
  assert.equal(await times(me), 60);
  // Everybody has their own.
  assert.deepEqual(await names('laila', other), []);
  await db.sql(`update public.friend_searches set searched_at = searched_at - interval '45 seconds'`);
  assert.deepEqual(await names('laila'), []);

  const columns = await db.sql(
    `select column_name as name from information_schema.columns
     where table_name = 'friend_searches' order by 1`,
  );
  assert.deepEqual(columns.map((c) => c.name), ['id', 'searched_at', 'user_id']);
});

test('600 a day, and the longer wait counts', async () => {
  await start();
  await past(me, 599, '20 hours');
  await names('laila');
  await fails(search(me, 'laila'), 'too_many_searches', /^(14400|14399)$/);
  await past(me, 60, '1 second');
  await fails(search(me, 'laila'), 'too_many_searches', /^(14400|14399)$/);
  await db.sql(`update public.friend_searches set searched_at = searched_at - interval '5 hours'`);
  assert.deepEqual(await names('laila'), []);
});

test('the hourly job forgets the searches of yesterday', async () => {
  await start();
  await past(me, 3, '25 hours');
  await past(me, 2, '23 hours');
  await db.sql('select public.expire_inactive_boards()');
  assert.equal(await times(me), 2);
  await db.call(me, 'delete_my_account');
  assert.equal(await times(me), 0);
});

test('guests and the tables are kept out', async () => {
  await start();
  await refused(db.asGuest(`select public.search_users('laila')`));
  await refused(db.asGuest(`select public.search_text('laila')`));
  for (const call of [
    'select * from public.friend_searches',
    'delete from public.friend_searches',
    'insert into public.friend_searches default values',
    `select public.is_spelled_like('a', 'b')`,
    'select public.friend_searches_per_minute()',
    'select public.friend_searches_per_day()',
    'select public.expire_inactive_boards()',
  ]) {
    await refused(db.as(me, call));
    await refused(db.asGuest(call));
  }
  // Signed in, but without a profile yet.
  const [user] = await db.sql(
    `insert into auth.users (email, raw_app_meta_data) values ('g@example.com', '{"provider": "google"}')
     returning id`,
  );
  await fails(search(user.id, 'laila'), 'profile_required');
});

test('searching changes nothing but its time', async () => {
  await start();
  const laila = await person('laila_k');
  await names('laila');
  assert.deepEqual(await db.sql('select * from public.friend_requests'), []);
  assert.deepEqual((await db.friendsOf(laila)).received, []);
  assert.equal(await times(me), 1);
});
