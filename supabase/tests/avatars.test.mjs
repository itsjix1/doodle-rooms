import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let user;
let userCount = 0;

const newUser = () => db.signUp(`artist_${++userCount}`);
const pen = (stroke = {}) => ({
  tool: 'pen',
  color: '#F07C9B',
  width: 24,
  points: [100, 100, 540.5, 900],
  ...stroke,
});
const eraser = (stroke = {}) => ({
  tool: 'eraser',
  width: 36,
  points: [540, 540],
  ...stroke,
});
const setAvatar = (userId, kind, preset = null, strokes = null) =>
  db.as(userId, 'select public.set_avatar($1, $2, $3)', [
    kind,
    preset,
    strokes === null ? null : JSON.stringify(strokes),
  ]);
const draw = (userId, strokes) => setAvatar(userId, 'drawn', null, strokes);
const avatarOf = async (userId) =>
  (
    await db.sql(
      `select avatar_color, avatar_kind, avatar_preset, avatar_strokes
       from public.profiles where id = $1`,
      [userId],
    )
  )[0];
const fails = (promise, code) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const defaultColor = '#B9AEF5';
const noAvatar = {
  avatar_color: defaultColor,
  avatar_kind: 'none',
  avatar_preset: null,
  avatar_strokes: null,
};

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());
beforeEach(async () => {
  user = await newUser();
});

test('a new user has no avatar, only the colour', async () => {
  assert.deepEqual(await avatarOf(user), noAvatar);
});

test('a preset, a drawing and none replace each other', async () => {
  await setAvatar(user, 'preset', 'animal_cat');
  assert.deepEqual(await avatarOf(user), {
    ...noAvatar,
    avatar_kind: 'preset',
    avatar_preset: 'animal_cat',
  });

  const strokes = [pen(), eraser(), pen({ tool: 'marker', points: [5, 5] })];
  // What does not belong to the kind is not stored.
  await setAvatar(user, 'drawn', 'animal_cat', strokes);
  assert.deepEqual(await avatarOf(user), {
    ...noAvatar,
    avatar_kind: 'drawn',
    avatar_strokes: strokes,
  });

  await setAvatar(user, 'none', 'animal_cat', strokes);
  assert.deepEqual(await avatarOf(user), noAvatar);
});

test('kinds and presets outside the lists are refused', async () => {
  for (const kind of [null, '', 'photo', 'PRESET']) {
    await fails(setAvatar(user, kind, 'animal_cat'), 'invalid_avatar_kind');
  }
  for (const preset of [null, '', 'animal_unicorn', 'Animal_cat', '../x']) {
    await fails(setAvatar(user, 'preset', preset), 'invalid_avatar_preset');
  }
  assert.deepEqual(await avatarOf(user), noAvatar);
});

test('every preset in the list can be chosen', async () => {
  const [{ ids }] = await db.sql('select public.avatar_preset_ids() as ids');
  assert.equal(ids.length, 24);
  assert.equal(new Set(ids).size, 24);
  for (const id of ids) await setAvatar(user, 'preset', id);
});

test('malformed drawings are refused', async () => {
  const bad = [
    null,
    [],
    {},
    'text',
    [null],
    [[1, 2]],
    [pen({ tool: 'spray' })],
    [pen({ tool: undefined })],
    [pen({ tool: 1 })],
    [pen({ color: 'red' })],
    [pen({ color: undefined })],
    [pen({ color: null })],
    [eraser({ color: '#FFFFFF' })],
    [pen({ width: 0 })],
    [pen({ width: 81 })],
    [pen({ width: '8' })],
    [pen({ width: 8.25 })],
    [pen({ points: undefined })],
    [pen({ points: [] })],
    [pen({ points: [1] })],
    [pen({ points: [1, 2, 3] })],
    [pen({ points: [1, '2'] })],
    [pen({ points: [1, null] })],
    [pen({ points: [[1, 2], [3, 4]] })],
    [pen({ points: [1.25, 2] })],
    [pen({ points: [-41, 2] })],
    // The canvas is square: what fits a board may lie outside of it.
    [pen({ points: [2, 1121] })],
    // No place for text.
    [pen({ note: 'call me' })],
    [pen({ id: crypto.randomUUID() })],
    [pen(), pen({ width: 0 })],
  ];
  for (const strokes of bad) {
    await assert.rejects(
      draw(user, strokes),
      { message: 'invalid_avatar_strokes', code: 'P0001' },
      JSON.stringify(strokes),
    );
  }
  assert.deepEqual(await avatarOf(user), noAvatar);
  // The edges of what is allowed.
  await draw(user, [pen({ width: 1, points: [-40, -40, 1120, 1120] })]);
  await draw(user, [pen({ width: 80, points: [0, 0.1] })]);
});

test('drawings have a limit of strokes, points and bytes', async () => {
  const dots = (count) => Array.from({ length: count }, () => pen({ points: [1, 1] }));
  await draw(user, dots(200));
  await fails(draw(user, dots(201)), 'avatar_too_large');

  const line = (points) => pen({ points: Array(points * 2).fill(7) });
  await draw(user, [line(1000), line(1000)]);
  await fails(draw(user, [line(1000), line(1001)]), 'avatar_too_large');

  // 24 KiB of jsonb text, where every value takes "1000.5, ".
  const long = (points) => pen({ points: Array(points * 2).fill(1000.5) });
  await draw(user, [long(1520)]);
  await fails(draw(user, [long(1550)]), 'avatar_too_large');
});

test('the table refuses what is over the limits, whoever writes it', async () => {
  const update = (values) =>
    db.sql(`update public.profiles set ${values} where id = $1`, [user]);
  const drawn = (strokes) =>
    update(`avatar_kind = 'drawn', avatar_strokes = '${JSON.stringify(strokes)}'`);
  const violates = (promise) => assert.rejects(promise, { code: '23514' });

  await violates(update(`avatar_kind = 'photo'`));
  await violates(update(`avatar_kind = 'preset'`));
  await violates(update(`avatar_kind = 'drawn'`));
  await violates(update(`avatar_preset = 'animal_cat'`));
  await violates(update(`avatar_kind = 'preset', avatar_preset = 'A cat!'`));
  await violates(drawn([]));
  await violates(drawn({}));
  await violates(drawn(Array(201).fill(pen({ points: [1, 1] }))));
  await violates(drawn([pen({ points: Array(4002).fill(7) })]));
  await violates(drawn([pen({ points: Array(3100).fill(1000.5) })]));
  await drawn([pen()]);
});

test('guests cannot set an avatar, nor users without a profile', async () => {
  await refused(db.asGuest(`select public.set_avatar('none')`));
  const [google] = await db.sql(
    `insert into auth.users (email, raw_app_meta_data)
     values ('new@example.com', '{"provider": "google"}') returning id`,
  );
  await fails(setAvatar(google.id, 'preset', 'animal_cat'), 'profile_required');
});

test('users only change their own avatar, and only with set_avatar', async () => {
  const other = await newUser();
  await setAvatar(user, 'preset', 'animal_fox');
  assert.deepEqual(await avatarOf(other), noAvatar);

  for (const change of [
    `avatar_kind = 'none'`,
    `avatar_preset = 'animal_cat'`,
    `avatar_strokes = '[]'`,
  ]) {
    for (const id of [user, other]) {
      const text = `update public.profiles set ${change} where id = '${id}'`;
      await refused(db.as(user, text));
      await refused(db.asGuest(text));
    }
  }
  // The profile of someone else is not readable either.
  const read = (id) =>
    db.as(user, 'select avatar_kind from public.profiles where id = $1', [id]);
  assert.deepEqual(await read(user), [{ avatar_kind: 'preset' }]);
  assert.deepEqual(await read(other), []);
});

test('the validation helpers are not part of the API', async () => {
  for (const call of [
    'select public.avatar_preset_ids()',
    `select public.avatar_stroke_valid('{}')`,
  ]) {
    await refused(db.as(user, call));
    await refused(db.asGuest(call));
  }
});

test('columns that were writable before still are', async () => {
  // The checks of the table run for this update too.
  await draw(user, [pen()]);
  await db.as(
    user,
    `update public.profiles set avatar_color = '#F07C9B', display_name = 'Mona'
     where id = $1`,
    [user],
  );
  assert.equal((await avatarOf(user)).avatar_color, '#F07C9B');
});

test('a moderator resets an avatar; nobody else can', async () => {
  await db.as(
    user,
    `update public.profiles set avatar_color = '#F07C9B' where id = $1`,
    [user],
  );
  const reset = 'select public.reset_avatar($1)';
  for (const set of [
    () => draw(user, [pen()]),
    () => setAvatar(user, 'preset', 'shape_sun'),
  ]) {
    await set();
    const before = await avatarOf(user);
    await refused(db.as(user, reset, [user]));
    await refused(db.as(await newUser(), reset, [user]));
    await refused(db.asGuest(reset, [user]));
    assert.deepEqual(await avatarOf(user), before);

    await db.asService(reset, [user]);
    assert.deepEqual(await avatarOf(user), { ...noAvatar, avatar_color: '#F07C9B' });
  }
  await fails(db.asService(reset, [crypto.randomUUID()]), 'user_not_found');
});

test('members of a board see the avatars of each other', async () => {
  const other = await newUser();
  const board = await db.createBoard(user);
  await db.join(other, board, { order: 1 });
  await setAvatar(user, 'preset', 'animal_owl');
  await draw(other, [pen()]);

  const rows = await db.as(user, 'select * from public.get_board_members($1)', [
    board.id,
  ]);
  assert.deepEqual(
    rows.map((r) => [
      r.user_id,
      r.avatar_color,
      r.avatar_kind,
      r.avatar_preset,
      r.avatar_strokes,
    ]),
    [
      [user, defaultColor, 'preset', 'animal_owl', null],
      [other, defaultColor, 'drawn', null, [pen()]],
    ],
  );
  assert.ok(!('birth_date' in rows[0]));
  // Recreated functions keep their grants.
  const members = 'select * from public.get_board_members($1)';
  await refused(db.asGuest(members, [board.id]));
  await fails(db.as(await newUser(), members, [board.id]), 'not_a_member');
});

test('voice access tells the avatar along with the name', async () => {
  const board = await db.createBoard(user);
  await setAvatar(user, 'preset', 'animal_owl');
  const access = 'select * from public.voice_access($1)';
  const [row] = await db.as(user, access, [board.id]);
  assert.match(row.display_name, /^artist_/);
  delete row.display_name;
  assert.deepEqual(row, {
    ...noAvatar,
    avatar_kind: 'preset',
    avatar_preset: 'animal_owl',
  });
  await refused(db.asGuest(access, [board.id]));
});

// --- The feed: each avatar once ---------------------------------------------

const showName = 'select public.set_post_name_shown($1, $2)';
/** What an app that knows avatars gets. */
const withAvatars = async (viewer, call) => {
  const text = `select public.${call} as answer`;
  const [row] = viewer ? await db.as(viewer, text) : await db.asGuest(text);
  return row.answer;
};
const feedCall = `get_community_feed('newest', 30, p_avatars => true)`;

test('a credit refers to its avatar only together with the name', async () => {
  const other = await newUser();
  await setAvatar(user, 'preset', 'animal_owl');
  await draw(other, [pen()]);
  const board = await db.finishedBoard(user, other);
  const post = await db.publish(user, board, { showName: true });
  const read = async (viewer) => {
    const { posts, avatars } = await withAvatars(viewer, feedCall);
    return { credits: posts.find((p) => p.id === post).credits, avatars };
  };
  const drawn = JSON.stringify(pen());

  for (const viewer of [null, user, other]) {
    const { credits, avatars } = await read(viewer);
    const [shown, hidden] = credits;
    assert.deepEqual(Object.keys(shown).sort(), ['avatar', 'me', 'name']);
    assert.match(shown.name, /^artist_/);
    assert.deepEqual(avatars[shown.avatar], {
      ...noAvatar,
      equipped_frame: null,
      equipped_title: null,
      avatar_kind: 'preset',
      avatar_preset: 'animal_owl',
    });
    // Not a trace of the other avatar, not even for the artist themselves.
    assert.deepEqual(hidden, { name: null, me: viewer === other });
    const strokes = Object.values(avatars).map((a) => a.avatar_strokes);
    assert.ok(!strokes.some((s) => s && JSON.stringify(s).includes(drawn)));
  }

  await db.as(other, showName, [post, true]);
  await db.as(user, showName, [post, false]);
  const { credits, avatars } = await read(null);
  assert.deepEqual(avatars[credits[0].avatar].avatar_strokes, [pen()]);
  assert.deepEqual(credits[1], { name: null, me: false });
});

test('an avatar is sent once, whoever has it and however often', async () => {
  await db.sql('delete from public.posts');
  const twin = await newUser();
  await draw(user, [pen(), eraser()]);
  await draw(twin, [pen(), eraser()]);
  for (let i = 0; i < 3; i++) {
    await db.publish(user, await db.finishedBoard(user), { showName: true });
  }
  await db.publish(twin, await db.finishedBoard(twin), { showName: true });

  const { posts, avatars } = await withAvatars(null, feedCall);
  const keys = posts.flatMap((p) => p.credits.map((c) => c.avatar));
  assert.equal(keys.length, 4);
  assert.equal(new Set(keys).size, 1);
  assert.deepEqual(Object.keys(avatars), [keys[0]]);
  // A hash of the picture that does not give away the user.
  assert.match(keys[0], /^[0-9a-f]{64}$/);

  await draw(user, [pen()]);
  const changed = await withAvatars(null, feedCall);
  const now = new Set(changed.posts.flatMap((p) => p.credits.map((c) => c.avatar)));
  assert.equal(now.size, 2);
  assert.ok(now.has(keys[0]));
  assert.deepEqual(Object.keys(changed.avatars).sort(), [...now].sort());

  // Only what the page needs.
  const page = await withAvatars(null, `get_community_feed('newest', 1, p_avatars => true)`);
  assert.equal(page.posts.length, 1);
  assert.deepEqual(Object.keys(page.avatars), [keys[0]]);
});

test('own posts, the top of the week and the inbox do the same', async () => {
  await db.sql('delete from public.posts');
  const other = await newUser();
  await setAvatar(user, 'preset', 'shape_star');
  const post = await db.publish(user, await db.finishedBoard(user, other), {
    showName: true,
  });
  await db.as(other, `select public.set_post_reaction($1, 'love', true)`, [post]);

  for (const [call, posts] of [
    ['my_posts(p_avatars => true)', (a) => a.posts],
    [`get_community_feed('top', p_avatars => true)`, (a) => a.posts],
    ['my_post_notices(p_avatars => true)', (a) => a.notices.map((n) => n.post)],
  ]) {
    const answer = await withAvatars(other, call);
    const [credit] = posts(answer)[0].credits;
    assert.equal(answer.avatars[credit.avatar].avatar_preset, 'shape_star', call);
  }
});

test('nothing to show is an empty page', async () => {
  await db.sql('delete from public.posts');
  const empty = { posts: [], avatars: {} };
  assert.deepEqual(await withAvatars(null, feedCall), empty);
  assert.deepEqual(await withAvatars(user, 'my_posts(p_avatars => true)'), empty);
  assert.deepEqual(await withAvatars(user, 'my_post_notices(p_avatars => true)'), {
    notices: [],
    avatars: {},
  });
});

test('apps up to 1.3.1 still get plain lists, without any avatar', async () => {
  await db.sql('delete from public.posts');
  const other = await newUser();
  await draw(user, [pen()]);
  await db.publish(user, await db.finishedBoard(user, other), { showName: true });

  for (const call of ['get_community_feed()', 'my_posts()', 'my_post_notices()']) {
    const answer = await withAvatars(other, call);
    assert.ok(Array.isArray(answer), call);
    assert.equal(answer.length, 1);
    assert.ok(!JSON.stringify(answer).includes('avatar_'), call);
    // Every field that version reads.
    const post = answer[0].post ?? answer[0];
    for (const field of [
      'id', 'kind', 'status', 'created_at', 'reaction_count', 'idea',
      'credits', 'name_shown', 'reactions', 'my_reactions',
    ]) {
      assert.ok(field in post, `${call} ${field}`);
    }
    assert.equal(typeof post.credits[0].name, 'string');
    assert.equal(typeof post.credits[0].me, 'boolean');
  }
});

test('the helpers behind it are not for users', async () => {
  for (const call of [
    `post_avatars_json('{}')`,
    `avatar_key('{}')`,
    `avatar_json(null)`,
  ]) {
    await refused(db.as(user, `select public.${call}`));
    await refused(db.asGuest(`select public.${call}`));
  }
  await refused(db.asGuest('select public.my_posts(p_avatars => true)'));
  await refused(db.asGuest('select public.my_post_notices(p_avatars => true)'));
});
