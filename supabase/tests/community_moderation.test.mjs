import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

// Feeds and the queue look at every post: start each test without any.
const shared = TestDatabase.create();
beforeEach(async () => {
  db = await shared;
  await db.sql('delete from public.posts');
});
after(() => db.close());

const newUser = () => db.signUp(`viewer_${++userCount}`);
const newUsers = async (count) => {
  const users = [];
  for (let i = 0; i < count; i++) users.push(await newUser());
  return users;
};

const fails = (promise, code, detail) =>
  assert.rejects(promise, (error) => {
    assert.equal(error.message, code);
    assert.equal(error.code, 'P0001');
    if (detail !== undefined) assert.match(`${error.detail}`, detail);
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

/** A post of a new user. */
const newPost = async () => {
  const author = await newUser();
  const board = await db.finishedBoard(author);
  return { author, board, id: await db.publish(author, board) };
};
/** Many posts, by as many authors as the daily limit asks for. */
const newPosts = async (count) => {
  const posts = [];
  let author;
  for (let i = 0; i < count; i++) {
    if (i % 6 === 0) author = await newUser();
    posts.push(await db.publish(author, await db.finishedBoard(author)));
  }
  return posts;
};
const react = async (userId, post, reaction, on = true) =>
  (
    await db.as(userId, 'select public.set_post_reaction($1, $2, $3) as counts', [
      post,
      reaction,
      on,
    ])
  )[0].counts;
const hide = (userId, post, hidden = true) =>
  db.as(userId, 'select public.set_post_hidden($1, $2)', [post, hidden]);
const status = async (post) =>
  (await db.sql('select status from public.posts where id = $1', [post]))[0].status;
const moderate = async (post, action) =>
  (
    await db.asService('select public.moderate_post($1, $2) as status', [post, action])
  )[0].status;
const ban = (userId, until) =>
  db.asService('select public.set_publish_ban($1, $2)', [userId, until]);
const queue = () => db.asService('select * from public.moderation_queue');

// --- Reactions -------------------------------------------------------------

test('one of each reaction per user, on and off', async () => {
  const post = (await newPost()).id;
  const [a, b] = await newUsers(2);

  assert.deepEqual(await react(a, post, 'love'), {
    love: 1,
    creative: 0,
    funny: 0,
    cute: 0,
  });
  // A retry does not count twice.
  assert.equal((await react(a, post, 'love')).love, 1);
  assert.equal((await react(b, post, 'love')).love, 2);
  await react(a, post, 'cute');

  const [shown] = await db.feed(a);
  assert.deepEqual(shown.reactions, { love: 2, creative: 0, funny: 0, cute: 1 });
  assert.deepEqual(shown.my_reactions, ['cute', 'love']);
  assert.equal(shown.reaction_count, 3);
  assert.deepEqual((await db.feed(null))[0].my_reactions, []);

  assert.equal((await react(a, post, 'love', false)).love, 1);
  assert.equal((await react(a, post, 'love', false)).love, 1);
  assert.equal((await db.feed(null))[0].reaction_count, 2);
});

test('only the four reactions, and only on posts that can be seen', async () => {
  const { id, author } = await newPost();
  const user = await newUser();
  for (const reaction of ['angry', '', null, 'LOVE']) {
    await fails(react(user, id, reaction), 'invalid_reaction');
  }
  await fails(react(user, crypto.randomUUID(), 'love'), 'post_not_found');
  await db.as(author, 'select public.withdraw_post($1)', [id]);
  await fails(react(user, id, 'love'), 'post_not_found');
});

// --- Feeds -----------------------------------------------------------------

test('top this week: most reactions first, a week back, in pages', async () => {
  const users = await newUsers(3);
  const [none, one, two, three, old] = await newPosts(5);
  for (const user of users) await react(user, three, 'love');
  for (const user of users) await react(user, old, 'love');
  await react(users[0], two, 'love');
  await react(users[0], two, 'funny');
  await react(users[0], one, 'cute');
  await db.sql(
    `update public.posts set created_at = now() - interval '7 days 1 second' where id = $1`,
    [old],
  );

  const top = await db.feed(null, 'top');
  assert.deepEqual(top.map((p) => p.id), [three, two, one]);
  assert.ok(!top.some((p) => p.id === none));
  const page = await db.feed(null, 'top', { limit: 2 });
  const rest = await db.feed(null, 'top', { limit: 2, before: page.at(-1) });
  assert.deepEqual([...page, ...rest].map((p) => p.id), [three, two, one]);

  await fails(db.feed(null, 'worst'), 'invalid_feed');
});

test('hiding a post is for oneself, and can be undone', async () => {
  const post = (await newPost()).id;
  const [a, b] = await newUsers(2);
  await react(b, post, 'love');
  await hide(a, post);
  await hide(a, post);
  for (const feed of ['newest', 'top']) {
    assert.deepEqual(await db.feed(a, feed), []);
    assert.equal((await db.feed(b, feed)).length, 1);
    assert.equal((await db.feed(null, feed)).length, 1);
  }
  await hide(a, post, false);
  assert.equal((await db.feed(a)).length, 1);
  await fails(hide(a, crypto.randomUUID()), 'post_not_found');
});

// --- Reports ---------------------------------------------------------------

test('one report per user and post, with one of the reasons', async () => {
  const post = (await newPost()).id;
  const user = await newUser();
  await fails(db.report(user, post, 'boring'), 'invalid_report_reason');
  await fails(db.report(user, post, null), 'invalid_report_reason');
  await db.report(user, post, 'personal_info');
  await fails(db.report(user, post, 'spam'), 'already_reported');

  // The reporter does not see it any more, the others do.
  assert.deepEqual(await db.feed(user), []);
  assert.equal((await db.feed(null)).length, 1);
});

test('members of the work withdraw it instead of reporting it', async () => {
  const { id, author } = await newPost();
  await fails(db.report(author, id), 'own_post');
});

test('at most 20 reports in 24 hours', async () => {
  const user = await newUser();
  const posts = await newPosts(22);
  for (const post of posts.slice(0, 20)) await db.report(user, post);
  await fails(db.report(user, posts[20]), 'report_limit', /^8[0-9]{4}$/);
  await db.sql(
    `update public.post_reports set created_at = now() - interval '24 hours 1 second'
     where post_id = $1`,
    [posts[0]],
  );
  await db.report(user, posts[20]);
  await fails(db.report(user, posts[21]), 'report_limit');
});

test('three different users hide a post for everyone', async () => {
  const { id, author, board } = await newPost();
  const users = await newUsers(4);
  await db.report(users[0], id, 'spam');
  await fails(db.report(users[0], id, 'spam'), 'already_reported');
  await db.report(users[1], id, 'spam');
  assert.equal(await status(id), 'published');
  await db.report(users[2], id, 'hateful');
  assert.equal(await status(id), 'hidden');

  assert.deepEqual(await db.feed(null), []);
  const strokes = 'select * from public.get_post_strokes($1)';
  await fails(db.asGuest(strokes, [id]), 'post_not_found');
  await fails(db.as(users[3], strokes, [id]), 'post_not_found');
  await fails(db.report(users[3], id), 'post_not_found');
  await fails(react(users[3], id, 'love'), 'post_not_found');

  // Its author still sees it, is told that it is hidden, and can withdraw it.
  assert.equal((await db.as(author, strokes, [id])).length, 1);
  const [mine] = await db.as(author, 'select public.my_posts() as posts');
  assert.equal(mine.posts[0].status, 'hidden');
  await fails(db.publish(author, board), 'already_published');
  await db.as(author, 'select public.withdraw_post($1)', [id]);
  assert.equal(await status(id), 'withdrawn');
});

// --- Moderation ------------------------------------------------------------

test('app users and guests cannot moderate', async () => {
  const { id, author } = await newPost();
  for (const call of [
    `select public.moderate_post('${id}', 'remove')`,
    `select public.set_publish_ban('${author}', 'infinity')`,
    'select * from public.moderation_queue',
  ]) {
    await refused(db.asGuest(call));
    await refused(db.as(author, call));
  }
  // Nor lift a ban on their own profile.
  await refused(
    db.as(
      author,
      'update public.profiles set publish_banned_until = null where id = $1',
      [author],
    ),
  );
});

test('the queue lists hidden posts first, then reported ones', async () => {
  const [hidden, reported] = [await newPost(), await newPost()];
  await newPost();
  const users = await newUsers(3);
  await db.report(users[0], reported.id, 'other');
  await db.report(users[0], hidden.id, 'spam');
  await db.report(users[1], hidden.id, 'spam');
  await db.report(users[2], hidden.id, 'hateful');

  const rows = await queue();
  assert.deepEqual(
    rows.map((r) => [r.post_id, r.status, r.open_reports, r.publisher_id]),
    [
      [hidden.id, 'hidden', 3, hidden.author],
      [reported.id, 'published', 1, reported.author],
    ],
  );
  assert.deepEqual(rows[0].reasons, { spam: 2, hateful: 1 });
  assert.match(rows[0].publisher, /^viewer_/);
});

test('restore shows a post again, and it takes three new reports to hide it', async () => {
  const { id } = await newPost();
  const users = await newUsers(6);
  for (const user of users.slice(0, 3)) await db.report(user, id);
  assert.equal(await moderate(id, 'restore'), 'published');
  assert.equal((await db.feed(null)).length, 1);
  assert.deepEqual(await queue(), []);

  await fails(db.report(users[0], id), 'already_reported');
  await db.report(users[3], id);
  await db.report(users[4], id);
  assert.equal(await status(id), 'published');
  await db.report(users[5], id);
  assert.equal(await status(id), 'hidden');
});

test('remove takes a post down; only a moderator brings it back', async () => {
  const { id, author, board } = await newPost();
  assert.equal(await moderate(id, 'remove'), 'removed');
  assert.deepEqual(await db.feed(null), []);
  await fails(db.publish(author, board), 'already_published');
  assert.equal(await moderate(id, 'restore'), 'published');
  await fails(moderate(id, 'burn'), 'invalid_action');
  await fails(moderate(crypto.randomUUID(), 'remove'), 'post_not_found');
});

test('withdrawing does not take reports out of the queue', async () => {
  const { id, author } = await newPost();
  await db.report(await newUser(), id, 'hateful');
  await db.as(author, 'select public.withdraw_post($1)', [id]);
  assert.deepEqual((await queue()).map((r) => [r.post_id, r.status]), [[id, 'withdrawn']]);
  // Nobody brings a withdrawn post back, not even a moderator.
  await fails(moderate(id, 'restore'), 'post_withdrawn');
  assert.equal(await moderate(id, 'remove'), 'withdrawn');
  assert.deepEqual(await queue(), []);
});

test('a ban stops publishing and reporting until it ends', async () => {
  const other = (await newPost()).id;
  const user = await newUser();
  const board = await db.finishedBoard(user);

  await ban(user, new Date(Date.now() + 3600_000).toISOString());
  await fails(db.publish(user, board), 'publish_banned', /^3[56][0-9]{2}$/);
  await fails(db.report(user, other), 'publish_banned');
  // Looking and reacting still work.
  assert.equal((await db.feed(user)).length, 1);
  await react(user, other, 'love');

  await ban(user, 'infinity');
  await fails(db.publish(user, board), 'publish_banned');
  await ban(user, new Date(Date.now() - 1000).toISOString());
  const post = await db.publish(user, board);
  // Banned users can still take their posts back.
  await ban(user, 'infinity');
  await db.as(user, 'select public.withdraw_post($1)', [post]);
  await ban(user, null);
  await db.report(user, other);
  await fails(ban(crypto.randomUUID(), 'infinity'), 'user_not_found');
});

// --- MODERATION.md ---------------------------------------------------------

test('every query of the moderation guide works', async () => {
  const guide = readFileSync(
    new URL('../../MODERATION.md', import.meta.url),
    'utf8',
  );
  const queries = [...guide.matchAll(/```sql\r?\n([\s\S]*?)```/g)].map((m) => m[1]);
  assert.ok(queries.length >= 8, `${queries.length} queries`);
  const { id, author } = await newPost();
  for (const user of await newUsers(3)) await db.report(user, id);
  // For the pictures of avatars.
  await db.as(author, `select public.set_avatar('drawn', null, $1)`, [
    JSON.stringify([
      { tool: 'pen', color: '#1E1E24', width: 20, points: [100, 100, 900, 900] },
      { tool: 'eraser', width: 30, points: [500, 500] },
    ]),
  ]);
  const [{ username }] = await db.sql(
    'select username from public.profiles where id = $1',
    [author],
  );
  for (const query of queries) {
    const filled = query
      .replaceAll('POST_ID', id)
      .replaceAll('USER_ID', author)
      .replaceAll('USERNAME', username);
    assert.ok(!/[A-Z]+_ID\b|USERNAME/.test(filled), filled);
    const rows = await db.sql(filled);
    if (filled.includes('<svg')) {
      assert.match(rows[0].svg, /^<svg .*<polyline .*<\/svg>$/s);
    }
  }
});
