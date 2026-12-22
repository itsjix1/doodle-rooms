import assert from 'node:assert/strict';
import { after, beforeEach, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

const shared = TestDatabase.create();
beforeEach(async () => {
  db = await shared;
  await db.sql('delete from public.posts');
  await db.sql('delete from public.weekly_events');
});
after(() => db.close());

const newUser = () => db.signUp(`guest_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, { message: code, code: 'P0001' });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const shift = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
};
const weekOf = async (at) =>
  (await db.sql('select public.event_week_of($1)::text as week', [at]))[0].week;
const thisWeek = async () => (await db.call(null, 'get_weekly_event')).event.week;
const theme = async (week) =>
  (await db.sql('select e.text_ar, e.text_en from public.event_of_week($1) as e', [week]))[0];
const posts = async (userId, week, ...page) =>
  (await db.call(userId, 'get_event_posts', week, ...page)).posts;
const publish = async (user, event) => db.publish(user, await db.finishedBoard(user), { event });
const events = (user) =>
  db.sql(
    `select source_key, amount from public.xp_events
     where user_id = $1 and kind = 'event_joined' order by source_key`,
    [user],
  );
/** Moves an event and its posts [weeks] into the past. */
const age = async (week, weeks) => {
  const old = shift(week, -7 * weeks);
  await db.sql(
    'insert into public.weekly_events select $2, text_ar, text_en from public.weekly_events where week = $1',
    [week, old],
  );
  await db.sql(
    'update public.posts set event_week = $2, created_at = created_at - $3::interval where event_week = $1',
    [week, old, `${weeks * 7} days`],
  );
  await db.sql('delete from public.weekly_events where week = $1', [week]);
  return old;
};

// --- Which week, which theme ------------------------------------------------

test('a week starts on Monday at 00:00 UTC', async () => {
  assert.equal(await weekOf('2026-12-27T23:59:59.999Z'), '2026-12-21');
  assert.equal(await weekOf('2026-12-28T00:00:00Z'), '2026-12-28');
  // The same moments, told in other time zones.
  assert.equal(await weekOf('2026-12-28T02:59:59+03:00'), '2026-12-21');
  assert.equal(await weekOf('2026-12-28T03:00:00+03:00'), '2026-12-28');
  assert.equal(await weekOf('2026-12-27T19:00:00-05:00'), '2026-12-28');
  // Over the end of a year.
  assert.equal(await weekOf('2027-01-01T12:00:00Z'), '2026-12-28');
});

test('there are 26 themes in both languages, and they take turns', async () => {
  const themes = await db.sql('select * from public.event_themes order by position');
  assert.equal(themes.length, 26);
  for (const t of themes) {
    assert.match(t.text_ar, /^[\u0600-\u06FF ]+$/);
    assert.match(t.text_en, /^[A-Za-z ]+$/);
  }
  for (const start of ['2026-12-21', '2027-06-21', '2026-06-22']) {
    for (let i = 0; i < 26; i++) {
      assert.equal((await theme(shift(start, i * 7))).text_en, themes[i].text_en, start);
    }
  }
});

test('the event says its theme and when it ends', async () => {
  const { event, server_now: now } = await db.call(null, 'get_weekly_event');
  assert.deepEqual(Object.keys(event).sort(), [
    'ends_at', 'starts_at', 'text_ar', 'text_en', 'week',
  ]);
  const [starts, ends] = [Date.parse(event.starts_at), Date.parse(event.ends_at)];
  assert.equal(new Date(starts).toISOString(), `${event.week}T00:00:00.000Z`);
  assert.equal(new Date(starts).getUTCDay(), 1);
  assert.equal(ends - starts, 7 * 24 * 3600 * 1000);
  assert.ok(starts <= Date.parse(now) && Date.parse(now) < ends);
});

test('without themes there is no event, and nothing to add a post to', async () => {
  const week = await thisWeek();
  await db.sql('create temp table kept as select * from public.event_themes');
  await db.sql('delete from public.event_themes');
  try {
    assert.equal((await db.call(null, 'get_weekly_event')).event, null);
    await fails(publish(await newUser(), week), 'event_not_found');
  } finally {
    await db.sql('insert into public.event_themes select * from kept');
  }
});

test('a week with a post keeps its theme when the list changes', async () => {
  const week = await thisWeek();
  const { text_en: before } = await theme(week);
  await publish(await newUser(), week);
  await db.sql(`update public.event_themes set text_en = text_en || ' two'`);
  assert.equal((await theme(week)).text_en, before);
  await db.sql(`update public.event_themes set text_en = left(text_en, -4)`);
});

// --- Adding a post ------------------------------------------------------------

test('a post joins the current event, and only that one', async () => {
  const user = await newUser();
  const week = await thisWeek();
  const board = await db.finishedBoard(user);
  for (const other of [shift(week, -7), shift(week, 7), shift(week, 1)]) {
    await fails(db.publish(user, board, { event: other }), 'event_over');
  }
  assert.deepEqual(await db.feed(null), []);
  const post = await db.publish(user, board, { event: week });
  const plain = await publish(user, null);

  assert.deepEqual((await posts(null, week)).map((p) => p.id), [post]);
  // It is in the community like any other.
  assert.deepEqual((await db.feed(null)).map((p) => p.id).sort(), [post, plain].sort());
  assert.deepEqual((await posts(null, week))[0], (await db.feed(null)).find((p) => p.id === post));
});

test('a team round and a versus drawing can join, too', async () => {
  const [a, b] = [await newUser(), await newUser()];
  const week = await thisWeek();
  for (const mode of ['team', 'versus']) {
    const board = await db.createChallenge(a, { mode });
    await db.join(b, board, { order: 1 });
    const round = await db.round(a, board);
    await db.challenge(a, 'start_challenge_round', round.id);
    await db.saveRoundStrokes(a, round, 1);
    await db.setRemaining(round, -10);
    const { drawings } = (await db.challenge(a, 'reveal_challenge_round', round.id)).round;
    const drawing = mode === 'versus' ? drawings.find((d) => d.author_id === a) : undefined;
    await db.publish(a, board, { round, drawing, event: week });
  }
  assert.deepEqual((await posts(a, week)).map((p) => p.kind).sort(), ['team', 'versus']);
});

test('the limit of posts counts them', async () => {
  const user = await newUser();
  const week = await thisWeek();
  for (let i = 0; i < 6; i++) await publish(user, i % 2 ? week : null);
  await fails(publish(user, week), 'publish_limit');
});

test('a user who may not publish cannot add one either', async () => {
  const user = await newUser();
  await db.sql(`select public.set_publish_ban($1, 'infinity')`, [user]);
  await fails(publish(user, await thisWeek()), 'publish_banned');
});

// --- XP -----------------------------------------------------------------------

test('30 XP once a week, for the one who published', async () => {
  const [user, friend] = [await newUser(), await newUser()];
  const week = await thisWeek();
  const post = await db.publish(user, await db.finishedBoard(user, friend), { event: week });
  await publish(user, week);
  assert.deepEqual(await events(user), [{ source_key: week, amount: 30 }]);
  assert.deepEqual(await events(friend), []);

  // Withdrawing takes nothing away, and another post gives nothing again.
  await db.call(user, 'withdraw_post', post);
  await publish(user, week);
  assert.equal((await events(user)).length, 1);

  // The next week counts again.
  const old = await age(week, 1);
  await db.sql(
    `update public.xp_events set source_key = $2, created_at = created_at - interval '7 days'
     where user_id = $1 and kind = 'event_joined'`,
    [user, old],
  );
  await db.sql(`update public.posts set created_at = created_at - interval '2 days'`);
  await publish(user, week);
  assert.deepEqual(await events(user), [
    { source_key: old, amount: 30 },
    { source_key: week, amount: 30 },
  ]);
});

test('a post outside the event gives no event XP', async () => {
  const user = await newUser();
  await publish(user, null);
  assert.deepEqual(await events(user), []);
});

test('events unlock their achievements and rewards', async () => {
  const user = await newUser();
  const mine = () => db.call(user, 'my_progress');
  await publish(user, await thisWeek());
  const unlocked = (p) => p.achievements.filter((a) => a.unlocked_at).map((a) => a.id);
  assert.ok(unlocked(await mine()).includes('events_1'));
  const more = (n) =>
    db.sql(
      `insert into public.xp_events (user_id, kind, source_key, amount)
       select $1, 'event_joined', 'week ' || gen_random_uuid(), 30 from generate_series(1, $2)`,
      [user, n],
    );
  await fails(db.call(user, 'equip_reward', 'title', 'title_weeks'), 'reward_locked');
  await more(4);
  await db.call(user, 'equip_reward', 'title', 'title_weeks');
  await fails(db.call(user, 'equip_reward', 'frame', 'frame_bunting'), 'reward_locked');
  await more(10);
  await db.call(user, 'equip_reward', 'frame', 'frame_bunting');
  assert.ok(unlocked(await mine()).includes('events_15'));
});

// --- Reading --------------------------------------------------------------------

test('pages, newest first, with the avatars of shown names only', async () => {
  const [a, b] = [await newUser(), await newUser()];
  const week = await thisWeek();
  const ids = [];
  for (let i = 0; i < 5; i++) {
    const id = await db.publish(i % 2 ? a : b, await db.finishedBoard(i % 2 ? a : b), {
      event: week,
      showName: i === 4,
    });
    await db.sql('update public.posts set created_at = now() - make_interval(mins => $2) where id = $1', [id, 10 - i]);
    ids.unshift(id);
  }
  const first = await db.call(null, 'get_event_posts', week, 3);
  assert.deepEqual(first.posts.map((p) => p.id), ids.slice(0, 3));
  assert.equal(Object.keys(first.avatars).length, 1);
  assert.equal(first.posts[0].credits[0].avatar, Object.keys(first.avatars)[0]);
  const last = first.posts.at(-1);
  const rest = await posts(null, week, 3, last.created_at, last.id);
  assert.deepEqual(rest.map((p) => p.id), ids.slice(3));
});

test('hidden, reported, removed and withdrawn posts are gone from the event', async () => {
  const [author, reader] = [await newUser(), await newUser()];
  const week = await thisWeek();
  const ids = [];
  for (let i = 0; i < 4; i++) ids.push(await publish(author, week));
  await db.call(reader, 'set_post_hidden', ids[0], true);
  await db.report(reader, ids[1]);
  assert.deepEqual((await posts(reader, week)).map((p) => p.id).sort(), ids.slice(2).sort());
  assert.equal((await posts(null, week)).length, 4);

  for (let i = 0; i < 2; i++) await db.report(await newUser(), ids[1]);
  await db.sql(`select public.moderate_post($1, 'remove')`, [ids[2]]);
  await db.call(author, 'withdraw_post', ids[3]);
  assert.deepEqual((await posts(null, week)).map((p) => p.id), [ids[0]]);
  // Restored, it is back in its event.
  await db.sql(`select public.moderate_post($1, 'restore')`, [ids[2]]);
  assert.equal((await posts(null, week)).length, 2);
});

test('past events are listed while they have a post, for signed-in users', async () => {
  const user = await newUser();
  const week = await thisWeek();
  await publish(user, week);
  const two = await age(week, 2);
  const gone = await publish(user, week);
  const one = await age(week, 1);
  await publish(user, week);

  const past = (...args) => db.call(user, 'get_past_events', ...args);
  assert.deepEqual((await past()).map((e) => e.week), [one, two]);
  assert.deepEqual((await past(1)).map((e) => e.week), [one]);
  assert.deepEqual((await past(1, one)).map((e) => e.week), [two]);
  assert.deepEqual((await posts(user, one)).map((p) => p.id), [gone]);
  await db.call(user, 'withdraw_post', gone);
  assert.deepEqual((await past()).map((e) => e.week), [two]);

  await refused(db.call(null, 'get_past_events'));
  await fails(posts(null, two), 'event_over');
  await fails(posts(null, null), 'event_over');
});

test('guests read the event and nothing else; the tables are closed', async () => {
  const user = await newUser();
  for (const table of ['event_themes', 'weekly_events']) {
    for (const call of [`select * from public.${table}`, `delete from public.${table}`]) {
      await refused(db.as(user, call));
      await refused(db.asGuest(call));
    }
  }
  for (const helper of [
    'event_week_of(now())', `event_of_week('2026-12-21')`, 'event_json(null)',
  ]) {
    await refused(db.as(user, `select public.${helper}`));
    await refused(db.asGuest(`select public.${helper}`));
  }
  await refused(db.asGuest(`select public.publish_work('${user}', p_event_week => '2026-12-21')`));
});

test('the posts of an event go with the account', async () => {
  const user = await newUser();
  const week = await thisWeek();
  await publish(user, week);
  await db.call(user, 'delete_my_account');
  assert.deepEqual(await posts(null, week), []);
  assert.deepEqual(await db.sql('select 1 from public.xp_events where user_id = $1', [user]), []);
});
