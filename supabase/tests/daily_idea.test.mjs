import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`thinker_${++userCount}`);
const fails = (promise, code) =>
  assert.rejects(promise, { message: code, code: 'P0001' });
const refused = (promise) => assert.rejects(promise, { code: '42501' });

const today = async () =>
  (await db.sql(`select ((now() at time zone 'UTC')::date)::text as day`))[0].day;
const shift = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
};
/** The idea the server picks for [day]. */
const pick = async (day) =>
  (
    await db.sql(
      `select i.day::text, i.prompt_id, i.text_ar, i.text_en, i.mood, i.cycle
       from public.idea_of_day($1) as i`,
      [day],
    )
  )[0];
const reset = async () => {
  await db.sql('delete from public.board_ideas');
  await db.sql('delete from public.daily_ideas');
};
const open = (user, day, { title = 'Idea', players = 4, visibility = 'private' } = {}) =>
  db
    .as(user, 'select * from public.create_idea_board($1, $2, $3, $4)', [
      day, title, players, visibility,
    ])
    .then((rows) => rows[0]);

test('everyone gets the same idea of the list, all day', async () => {
  const [a, b] = [await newUser(), await newUser()];
  const idea = await db.call(a, 'get_daily_idea');
  assert.deepEqual(Object.keys(idea).sort(), ['day', 'mood', 'text_ar', 'text_en']);
  assert.equal(idea.day, await today());
  assert.deepEqual(await db.call(b, 'get_daily_idea'), idea);
  assert.deepEqual(await db.call(a, 'get_daily_idea'), idea);
  const [prompt] = await db.sql(
    'select mood, text_ar from public.challenge_prompts where text_en = $1',
    [idea.text_en],
  );
  assert.deepEqual(prompt, { mood: idea.mood, text_ar: idea.text_ar });
});

test('no idea repeats before the list is used up, over several cycles', async () => {
  await reset();
  const [{ n }] = await db.sql(
    'select count(*)::int as n from public.challenge_prompts where active',
  );
  const picked = [];
  for (let i = 0; i < n * 3; i++) picked.push(await pick(shift('2030-01-01', i)));
  for (let cycle = 0; cycle < 3; cycle++) {
    const ids = picked.slice(cycle * n, (cycle + 1) * n).map((p) => p.prompt_id);
    assert.equal(new Set(ids).size, n, `cycle ${cycle}`);
  }
  // Not even where one cycle meets the next.
  for (let i = 1; i < picked.length; i++) {
    assert.notEqual(picked[i].prompt_id, picked[i - 1].prompt_id, picked[i].day);
  }
  await reset();
});

test('a new idea joins the running cycle once; a retired one is not picked', async () => {
  await reset();
  const [{ n }] = await db.sql(
    'select count(*)::int as n from public.challenge_prompts where active',
  );
  const first = await pick('2030-01-01');
  const [retired] = await db.sql(
    `update public.challenge_prompts set active = false
     where id = (select min(id) from public.challenge_prompts where id <> $1)
     returning id`,
    [first.prompt_id],
  );
  const [added] = await db.sql(
    `insert into public.challenge_prompts (mood, text_ar, text_en)
     values ('cozy', 'فكرة جديدة', 'A new idea') returning id`,
  );
  const ids = [first.prompt_id];
  // One was retired and one added, so a cycle is as long as before.
  for (let i = 1; i < n; i++) ids.push((await pick(shift('2030-01-01', i))).prompt_id);
  assert.equal(new Set(ids).size, n);
  assert.ok(ids.includes(added.id));
  assert.ok(!ids.includes(retired.id));

  // A deleted one keeps its text on its day.
  const day = shift('2030-01-01', ids.indexOf(added.id));
  await db.sql('delete from public.challenge_prompts where id = $1', [added.id]);
  assert.deepEqual(
    [(await pick(day)).prompt_id, (await pick(day)).text_en],
    [null, 'A new idea'],
  );
  await db.sql('update public.challenge_prompts set active = true');
  await reset();
});

test('with one idea left it is every day, with none there is no card', async () => {
  await reset();
  const user = await newUser();
  await db.sql(
    'update public.challenge_prompts set active = id = (select min(id) from public.challenge_prompts)',
  );
  assert.equal(
    (await pick('2030-01-01')).prompt_id,
    (await pick('2030-01-02')).prompt_id,
  );
  await db.sql('update public.challenge_prompts set active = false');
  assert.equal(await db.call(user, 'get_daily_idea'), null);
  await db.sql('update public.challenge_prompts set active = true');
  assert.notEqual(await db.call(user, 'get_daily_idea'), null);
  await reset();
});

test('ideas members write are never picked', async () => {
  const user = await newUser();
  const board = await db.createChallenge(user);
  const round = await db.round(user, board);
  await db.challenge(user, 'add_challenge_candidate', round.id, crypto.randomUUID(), null, 'secret');
  const [{ n }] = await db.sql(
    `select count(*)::int as n from public.challenge_prompts where text_en = 'secret'`,
  );
  assert.equal(n, 0);
});

test('a board with the idea is a normal board, and its members see it', async () => {
  await reset();
  const [owner, member, stranger] = [await newUser(), await newUser(), await newUser()];
  const idea = await db.call(owner, 'get_daily_idea');
  const board = await open(owner, idea.day, { title: '  My   idea ', visibility: 'public' });
  assert.equal(board.type, 'free');
  assert.equal(board.title, 'My idea');
  assert.equal(board.visibility, 'public');
  assert.equal(board.status, 'active');
  assert.deepEqual(
    Object.keys(board).sort(),
    Object.keys(await db.createBoard(owner)).sort(),
  );
  await db.join(member, board, { order: 1 });
  for (const user of [owner, member]) {
    assert.deepEqual(await db.call(user, 'get_board_idea', board.id), idea);
  }
  await fails(db.call(stranger, 'get_board_idea', board.id), 'not_a_member');
  assert.equal(await db.call(owner, 'get_board_idea', (await db.createBoard(owner)).id), null);

  // The idea stays when the day is over, and goes with the board.
  await db.sql('delete from public.boards where id = $1', [board.id]);
  const [{ n }] = await db.sql('select count(*)::int as n from public.board_ideas');
  assert.equal(n, 0);
});

test('only the idea of today or yesterday, with the rules of any board', async () => {
  await reset();
  const user = await newUser();
  const day = await today();
  await fails(open(user, day), 'idea_not_available');
  for (const d of [-2, -1, 0, 1]) await pick(shift(day, d));
  await open(user, day);
  await open(user, shift(day, -1));
  for (const other of [shift(day, -2), shift(day, 1), null]) {
    await fails(open(user, other), 'idea_not_available');
  }
  await fails(open(user, day, { title: ' ' }), 'invalid_title');
  await fails(open(user, day, { players: 5 }), 'invalid_max_players');
  await fails(open(user, day, { visibility: 'secret' }), 'invalid_visibility');
  for (let i = 0; i < 8; i++) await open(user, day);
  await fails(open(user, day), 'too_many_boards');
});

test('the idea gives no XP and leaves no trace of who saw it', async () => {
  await reset();
  const user = await newUser();
  const { day } = await db.call(user, 'get_daily_idea');
  const board = await open(user, day, { players: 2 });
  await db.saveStrokes(user, board, 1);
  await db.as(user, 'select * from public.vote_finish($1)', [board.id]);
  assert.equal((await db.sql('select status from public.boards where id = $1', [board.id]))[0].status, 'finished');
  assert.deepEqual(await db.sql('select 1 from public.xp_events where user_id = $1', [user]), []);
  const columns = await db.sql(
    `select column_name from information_schema.columns
     where table_schema = 'public' and table_name in ('daily_ideas', 'board_ideas')
       and column_name like '%user%'`,
  );
  assert.deepEqual(columns, []);
});

test('nothing for guests, no tables and no helpers for users', async () => {
  const user = await newUser();
  const day = await today();
  for (const call of [
    'get_daily_idea()',
    `create_idea_board('${day}', 'x', 2, 'private')`,
    `get_board_idea('${user}')`,
  ]) {
    await refused(db.asGuest(`select public.${call}`));
  }
  for (const call of [
    `select public.idea_of_day('${day}')`,
    'select public.daily_idea_json(null)',
    'select * from public.daily_ideas',
    'delete from public.daily_ideas',
    'select * from public.board_ideas',
    `insert into public.board_ideas values ('${user}', '${day}')`,
  ]) {
    await refused(db.as(user, call));
    await refused(db.asGuest(call));
  }
});
