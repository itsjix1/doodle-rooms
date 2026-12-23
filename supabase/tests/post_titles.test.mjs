// Titles of community posts: *_post_titles.sql.
import assert from 'node:assert/strict';
import { after, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

const shared = TestDatabase.create();
beforeEach(async () => {
  db = await shared;
  await db.sql('delete from public.posts');
});
after(() => db.close());

const newUser = () => db.signUp(`titled_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, (error) => {
    assert.deepEqual([error.message, error.code], [code, 'P0001']);
    return true;
  });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const add = (user, post, title) => db.call(user, 'add_post_title', post, title);
const clear = async (post) =>
  (await db.asService('select public.clear_post_title($1) as title', [post]))[0].title;
const moderate = (post, action) =>
  db.asService('select public.moderate_post($1, $2)', [post, action]);
const titleOf = async (post) =>
  (await db.sql('select title from public.posts where id = $1', [post]))[0].title;
const mine = async (user) => (await db.call(user, 'my_posts')) ?? [];

/** A finished board of two, published by the first. */
const published = async (options) => {
  const [publisher, member] = [await newUser(), await newUser()];
  const board = await db.finishedBoard(publisher, member);
  return { publisher, member, board, id: await db.publish(publisher, board, options) };
};

test('a post has the title it was published with, trimmed and collapsed', async () => {
  const { id } = await published({ title: '  قط \n على   القمر ' });
  assert.equal(await titleOf(id), 'قط على القمر');
  const [post] = await db.feed(null);
  assert.equal(post.title, 'قط على القمر');
});

test('without a title it has none, and never that of the board', async () => {
  const { id, board } = await published();
  assert.ok((await db.sql('select title from public.boards where id = $1', [board.id]))[0].title);
  assert.equal(await titleOf(id), null);
  const [post] = await db.feed(null);
  assert.equal(post.title, null);
  assert.ok(!JSON.stringify(post).includes(board.title));
});

test('one to forty characters, or the work is not published', async () => {
  const user = await newUser();
  const board = await db.finishedBoard(user);
  for (const title of ['', '   ', '\n\t', 'x'.repeat(41), 'ق'.repeat(41)]) {
    await fails(db.publish(user, board, { title }), 'invalid_title');
  }
  assert.equal((await db.feed(null)).length, 0);
  // Characters, not bytes, and only after collapsing.
  const id = await db.publish(user, board, { title: `${'ق'.repeat(20)}     ${'ق'.repeat(19)}` });
  assert.equal([...(await titleOf(id))].length, 40);
});

test('what happens to the board does not change it', async () => {
  const { id, board } = await published({ title: 'Ours' });
  await db.sql(`update public.boards set title = 'Renamed' where id = $1`, [board.id]);
  assert.equal(await titleOf(id), 'Ours');
});

test('every list of posts has it: feeds, event, my posts and notices', async () => {
  const { event } = await db.call(null, 'get_weekly_event');
  const { id, publisher, member } = await published({ title: 'Moon cat', event: event.week });
  await db.as(await newUser(), `select public.set_post_reaction($1, 'love', true)`, [id]);
  const lists = {
    newest: await db.feed(member),
    top: await db.feed(member, 'top'),
    event: (await db.call(null, 'get_event_posts', event.week)).posts,
    'past event': (await db.call(member, 'get_event_posts', event.week)).posts,
    mine: await mine(publisher),
    notices: (await db.call(member, 'my_post_notices')).map((n) => n.post),
  };
  for (const [name, list] of Object.entries(lists)) {
    assert.deepEqual(list.map((p) => [p.id, p.title]), [[id, 'Moon cat']], name);
  }
});

test('the publisher adds a title once', async () => {
  const { id, publisher } = await published();
  assert.equal((await mine(publisher))[0].can_add_title, true);
  for (const title of [null, ' ', 'x'.repeat(41)]) {
    await fails(add(publisher, id, title), 'invalid_title');
  }
  assert.equal(await add(publisher, id, '  Late   title '), 'Late title');
  const [post] = await mine(publisher);
  assert.deepEqual([post.title, post.can_add_title], ['Late title', false]);
  await fails(add(publisher, id, 'Another'), 'title_already_set');
  assert.equal(await titleOf(id), 'Late title');
});

test('a title given when publishing cannot be changed', async () => {
  const { id, publisher } = await published({ title: 'First' });
  assert.equal((await mine(publisher))[0].can_add_title, false);
  await fails(add(publisher, id, 'Second'), 'title_already_set');
});

test('nobody else can add one, and the post does not say who could', async () => {
  const { id, member } = await published();
  const stranger = await newUser();
  await fails(add(member, id, 'Mine'), 'not_publisher');
  await fails(add(stranger, id, 'Mine'), 'not_credited');
  await fails(add(stranger, crypto.randomUUID(), 'Mine'), 'post_not_found');
  await refused(db.asGuest(`select public.add_post_title('${id}', 'Mine')`));
  assert.equal(await titleOf(id), null);
  for (const [name, posts] of Object.entries({
    member: await mine(member),
    stranger: await db.feed(stranger),
    guest: await db.feed(null),
  })) {
    assert.equal(posts[0].can_add_title, false, name);
  }
  // Also when the publisher deleted their account, where null meets null.
  await db.sql('update public.posts set publisher_id = null where id = $1', [id]);
  assert.equal((await db.feed(null))[0].can_add_title, false);
});

test('two at the same time: one title', async () => {
  const { id, publisher } = await published();
  const results = await Promise.allSettled([add(publisher, id, 'One'), add(publisher, id, 'Two')]);
  assert.equal(results.filter((r) => r.status === 'fulfilled').length, 1);
});

test('not to a post that is hidden, removed or withdrawn, or while banned', async () => {
  const { id, publisher } = await published();
  await db.asService('select public.set_publish_ban($1, $2)', [publisher, 'infinity']);
  await fails(add(publisher, id, 'Title'), 'publish_banned');
  await db.asService('select public.set_publish_ban($1, null)', [publisher]);

  for (let i = 0; i < 3; i++) await db.report(await newUser(), id);
  assert.equal((await mine(publisher))[0].can_add_title, false);
  await fails(add(publisher, id, 'Title'), 'post_not_published');
  await moderate(id, 'remove');
  await fails(add(publisher, id, 'Title'), 'post_not_published');
  await moderate(id, 'restore');
  assert.equal((await mine(publisher))[0].can_add_title, true);
  await db.call(publisher, 'withdraw_post', id);
  await fails(add(publisher, id, 'Title'), 'work_withdrawn');
});

test('hiding and removing a post takes its title from everybody else', async () => {
  const { id, publisher } = await published({ title: 'Reported' });
  const reader = await newUser();
  for (let i = 0; i < 3; i++) await db.report(await newUser(), id);
  assert.equal((await db.feed(reader)).length, 0);
  const [waiting] = await db.asService('select * from public.moderation_queue');
  assert.deepEqual([waiting.post_id, waiting.title, waiting.open_reports], [id, 'Reported', 3]);
  await moderate(id, 'remove');
  assert.equal((await db.feed(reader)).length, 0);
  // Its artists still see the drawing, and what it was called.
  assert.equal((await mine(publisher))[0].title, 'Reported');
});

test('a withdrawn post shows no title, not even in the notice', async () => {
  const { id, publisher, member } = await published({ title: 'Gone' });
  await db.call(publisher, 'withdraw_post', id);
  const [notice] = await db.call(member, 'my_post_notices');
  assert.deepEqual([notice.post.status, notice.post.title], ['withdrawn', null]);
});

test('a moderator takes a title away for good; the drawing stays', async () => {
  const { id, publisher } = await published({ title: 'Rude' });
  await db.report(await newUser(), id);
  assert.equal(await clear(id), 'Rude');
  const [post] = await mine(publisher);
  assert.deepEqual([post.status, post.title, post.can_add_title], ['published', null, false]);
  await fails(add(publisher, id, 'Rude again'), 'title_cleared');
  await moderate(id, 'restore');
  await fails(add(publisher, id, 'Rude again'), 'title_cleared');
  assert.equal(await titleOf(id), null);
  assert.equal(await clear(id), null);
});

test('clearing where there is no title changes nothing', async () => {
  const { id, publisher } = await published();
  assert.equal(await clear(id), null);
  assert.equal(await add(publisher, id, 'Fine'), 'Fine');
  await fails(clear(crypto.randomUUID()), 'post_not_found');
});

test('only a moderator can clear one, and nobody reads the queue', async () => {
  const { id, publisher } = await published({ title: 'Mine' });
  await refused(db.as(publisher, 'select public.clear_post_title($1)', [id]));
  await refused(db.asGuest(`select public.clear_post_title('${id}')`));
  await refused(db.as(publisher, `select public.clean_post_title('x')`));
  await refused(db.as(publisher, 'select * from public.moderation_queue'));
  await refused(db.as(publisher, `update public.posts set title = 'x'`));
});

test('there is one publish_work, and the call of 1.3.1 still works', async () => {
  const functions = await db.sql(
    `select oid::regprocedure::text as signature from pg_proc
     where pronamespace = 'public'::regnamespace and proname = 'publish_work'`,
  );
  assert.deepEqual(functions, [
    { signature: 'publish_work(uuid,uuid,uuid,boolean,date,text)' },
  ]);
  const user = await newUser();
  const board = await db.finishedBoard(user);
  await db.as(
    user,
    `select public.publish_work(p_board_id => $1, p_round_id => null,
       p_drawing_id => null, p_show_name => false)`,
    [board.id],
  );
  assert.equal((await mine(user))[0].title, null);
});
