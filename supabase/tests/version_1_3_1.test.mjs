// What the published version 1.3.1 calls answers as it did before the daily
// idea, the weekly event and friends: the same scenario runs on a database
// without those migrations and on one with all of them.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { penStrokes, TestDatabase } from './harness.mjs';

const firstNew = '20261222230000';
let old;
let now;

before(async () => {
  old = await TestDatabase.create({ before: firstNew });
  now = await TestDatabase.create();
});
after(async () => {
  await old.close();
  await now.close();
});

/** The keys and types of a value, without the values. */
const shape = (value) => {
  if (value === null) return 'null';
  if (value instanceof Date) return 'date';
  if (Array.isArray(value)) return value.map(shape);
  if (typeof value !== 'object') return typeof value;
  return Object.fromEntries(
    Object.keys(value).sort().map((key) => [key, shape(value[key])]),
  );
};

/** Calls with named parameters, as the app does. */
const rpc = (db, user, name, params = {}) => {
  const names = Object.keys(params);
  const list = names.map((n, i) => `${n} => $${i + 1}`).join(', ');
  const text = `select * from public.${name}(${list})`;
  const values = Object.values(params);
  return user ? db.as(user, text, values) : db.asGuest(text, values);
};

/** Every call of 1.3.1 on boards and the community, in one story. */
const story = async (db) => {
  const answers = {};
  const call = async (user, name, params, label = name) => {
    const rows = await rpc(db, user, name, params);
    answers[label] = shape(rows);
    return rows;
  };
  const [a, b, c] = [await db.signUp('old_a'), await db.signUp('old_b'), await db.signUp('old_c')];

  const [board] = await call(a, 'create_board', {
    p_type: 'free', p_title: 'Board', p_max_players: 3, p_visibility: 'private',
  });
  const [challenge] = await call(a, 'create_board', {
    p_type: 'challenge', p_title: 'Game', p_max_players: 4, p_visibility: 'private',
    p_challenge_mode: 'team', p_challenge_minutes: 5,
  }, 'create_board challenge');
  await call(b, 'join_board_by_code', { p_code: board.code });
  await call(b, 'join_board_by_code', { p_code: 'ZZZZZZZZ' }, 'join refused');
  await call(b, 'join_board_by_code', { p_code: challenge.code }, 'join challenge');
  await rpc(db, c, 'create_board', {
    p_type: 'free', p_title: 'Open', p_max_players: 4, p_visibility: 'public',
  });
  await call(b, 'quick_match', { p_challenges: true });
  await call(a, 'promote_member', { p_board_id: board.id, p_user_id: b });
  await call(c, 'join_board_by_code', { p_code: board.code }, 'join third');
  await call(a, 'remove_member', { p_board_id: board.id, p_user_id: c });
  await call(c, 'join_board_by_code', { p_code: board.code }, 'join after removal');
  await call(c, 'leave_board', { p_board_id: board.id });
  await call(a, 'get_board_members', { p_board_id: board.id });
  await call(a, 'my_boards');
  answers.boards = shape(await db.as(a, 'select * from public.boards where id = $1', [board.id]));

  await call(a, 'save_strokes', {
    p_board_id: board.id, p_strokes: JSON.stringify(penStrokes(2)),
  });
  await call(a, 'vote_finish', { p_board_id: board.id });
  await call(a, 'cancel_finish_vote', { p_board_id: board.id });
  await rpc(db, a, 'vote_finish', { p_board_id: board.id });
  await rpc(db, b, 'vote_finish', { p_board_id: board.id });
  await call(a, 'my_finished_boards', { p_limit: 20 });

  const [{ publish_work: post }] = await call(a, 'publish_work', {
    p_board_id: board.id, p_round_id: null, p_drawing_id: null, p_show_name: true,
  });
  await call(null, 'get_community_feed', { p_feed: 'newest', p_limit: 10 }, 'feed of a guest');
  await call(c, 'set_post_reaction', { p_post_id: post, p_reaction: 'love', p_on: true });
  await call(c, 'get_community_feed', { p_feed: 'newest', p_limit: 10 });
  await call(c, 'get_community_feed', { p_feed: 'top', p_limit: 10 }, 'top');
  await call(a, 'my_posts', { p_limit: 10 });
  await call(b, 'my_post_notices');
  await call(a, 'get_board_posts', { p_board_id: board.id });
  await call(null, 'get_post_strokes', { p_post_id: post, p_after_seq: 0, p_limit: 1000 });
  await call(b, 'set_post_name_shown', { p_post_id: post, p_shown: true });
  await call(c, 'set_post_hidden', { p_post_id: post, p_hidden: true });
  await call(c, 'report_post', { p_post_id: post, p_reason: 'spam' });
  await call(a, 'withdraw_post', { p_post_id: post });

  await call(a, 'get_challenge_state', { p_board_id: challenge.id });
  await call(a, 'get_challenge_history', { p_board_id: challenge.id });
  await call(null, 'is_username_available', { name: 'somebody' });
  await call(c, 'delete_my_account');
  return answers;
};

/** Takes the keys out that posts got with titles, and strokes with their
 * painting order and with shapes. The parser of 1.3.1 reads the keys it knows
 * and leaves others alone. */
const withoutNew = (value) => {
  if (Array.isArray(value)) return value.map(withoutNew);
  if (value === null || typeof value !== 'object') return value;
  if ('paint_order' in value) {
    // Strokes, read or saved: it takes the id and the seq, and paints by seq.
    const { paint_order: order, shape, ...stroke } = value;
    assert.equal(order, 'number');
    // Only strokes that are read say it.
    assert.equal(shape, 'points' in stroke ? 'boolean' : undefined);
    assert.ok('id' in stroke && 'seq' in stroke);
    found.strokes++;
    return stroke;
  }
  const { title, can_add_title: canAdd, ...rest } = value;
  const isPost = 'reaction_count' in value && 'my_reactions' in value;
  if (isPost) {
    // Its posts have no title.
    assert.deepEqual([title, canAdd], ['null', 'boolean']);
    found.posts++;
  }
  return Object.fromEntries(
    Object.entries(isPost ? rest : value).map(([key, v]) => [key, withoutNew(v)]),
  );
};
const found = { posts: 0, strokes: 0 };

test('the same calls give the same fields', async () => {
  const before = await story(old);
  const today = withoutNew(await story(now));
  assert.equal(found.posts, 5);
  assert.equal(found.strokes, 4);
  assert.ok(Object.keys(before).length > 30);
  for (const name of Object.keys(before)) {
    assert.deepEqual(today[name], before[name], name);
  }
});

test('the event is in no answer of before', async () => {
  const user = await now.signUp('event_user');
  const { event } = await now.call(null, 'get_weekly_event');
  await now.publish(user, await now.finishedBoard(user), { event: event.week });
  for (const name of ['get_community_feed', 'my_posts']) {
    const [row] = await rpc(now, user, name);
    assert.ok(Array.isArray(row[name]), name);
    assert.ok(!JSON.stringify(row[name]).includes('event'), name);
  }
});

const signatures = async (db) =>
  new Map(
    (
      await db.sql(
        `select p.proname as name, p.oid::regprocedure::text as signature,
                pg_get_function_result(p.oid) as result, p.proargnames as args,
                has_function_privilege('anon', p.oid, 'execute') as guests
         from pg_proc p
         where p.pronamespace = 'public'::regnamespace
           and has_function_privilege('authenticated', p.oid, 'execute')`,
      )
    ).map((f) => [f.name, f]),
  );

const strokeFunctions = [
  'get_board_strokes', 'get_post_strokes', 'get_round_strokes',
  'save_round_strokes', 'save_strokes',
];

test('no function is gone, overloaded or answers with another type', async () => {
  const [before, today] = [await signatures(old), await signatures(now)];
  for (const [name, f] of before) {
    const same = today.get(name);
    assert.ok(same, name);
    // Strokes got last columns that it does not read.
    const result = strokeFunctions.includes(name)
      ? same.result.replace(/, paint_order bigint(, shape boolean)?\)$/, ')')
      : same.result;
    assert.equal(result, f.result, name);
    assert.equal(same.guests, f.guests, name);
    if (name !== 'publish_work') assert.equal(same.signature, f.signature);
    // The names of the parameters, and new ones only after them.
    assert.deepEqual((same.args ?? []).slice(0, f.args?.length ?? 0), f.args ?? [], name);
  }
  const overloads = await now.sql(
    `select proname from pg_proc where pronamespace = 'public'::regnamespace
     group by proname having count(*) > 1`,
  );
  assert.deepEqual(overloads, []);
});

test('guests got two functions: the event and its posts', async () => {
  const [before, today] = [await signatures(old), await signatures(now)];
  const added = [...today.values()].filter((f) => !before.has(f.name));
  assert.deepEqual(added.filter((f) => f.guests).map((f) => f.name).sort(), [
    'get_event_posts', 'get_weekly_event',
  ]);
});

test('every new table is closed, and every new function is pinned down', async () => {
  const tables = async (db) =>
    (
      await db.sql(
        `select c.relname as name, c.relrowsecurity as rls,
                has_table_privilege('anon', c.oid, 'select, insert, update, delete')
                  or has_table_privilege('authenticated', c.oid, 'select, insert, update, delete') as open
         from pg_class c
         where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'`,
      )
    );
  const known = new Set((await tables(old)).map((t) => t.name));
  const added = (await tables(now)).filter((t) => !known.has(t.name));
  assert.deepEqual(added.map((t) => t.name).sort(), [
    'board_ideas', 'board_invites', 'board_removals', 'daily_ideas', 'event_themes',
    'friend_requests', 'friend_searches', 'friendships', 'user_blocks', 'username_lookups', 'weekly_events',
  ]);
  for (const t of added) assert.deepEqual([t.rls, t.open], [true, false], t.name);

  const loose = await now.sql(
    `select p.proname from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and (
         not coalesce(p.proconfig, '{}') @> array['search_path=""']
         or (has_function_privilege('authenticated', p.oid, 'execute') and not p.prosecdef
             and p.proname not in ('board_id_from_topic', 'board_id_from_media_path', 'search_text'))
       )`,
  );
  assert.deepEqual(loose, []);
});
