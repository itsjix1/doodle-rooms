import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { imageItem, TestDatabase, textItem } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`crafter_${++userCount}`);

/** A scrapbook with an admin, a member and someone who is not on it. */
const setUp = async () => {
  const [admin, member, stranger] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(admin, { type: 'scrapbook' });
  await db.join(member, board, { order: 1 });
  return { admin, member, stranger, board };
};

const fails = (promise, code, message) =>
  assert.rejects(
    promise,
    (error) => {
      assert.equal(error.message, code);
      assert.equal(error.code, 'P0001');
      return true;
    },
    message,
  );

const items = (userId, board) =>
  db.as(userId, 'select * from public.get_board_items($1)', [board.id]);
const reorder = async (userId, board, id, to) =>
  (
    await db.as(userId, 'select * from public.reorder_board_item($1, $2, $3)', [
      board.id,
      id,
      to,
    ])
  )[0];
const remove = async (userId, board, id) =>
  (
    await db.as(userId, 'select public.delete_board_item($1, $2) as deleted', [
      board.id,
      id,
    ])
  )[0].deleted;
const boardRow = async (board) =>
  (await db.sql('select * from public.boards where id = $1', [board.id]))[0];
const finish = (board) =>
  db.sql(
    `update public.boards set status = 'finished', finished_at = now() where id = $1`,
    [board.id],
  );

// --- create_board ----------------------------------------------------------

test('scrapbook boards can be created, and only as private ones', async () => {
  const user = await newUser();
  const board = await db.createBoard(user, { type: 'scrapbook', maxPlayers: 3 });
  assert.equal(board.type, 'scrapbook');
  assert.equal(board.visibility, 'private');
  assert.equal(board.max_players, 3);
  await fails(
    db.createBoard(user, { type: 'scrapbook', visibility: 'public' }),
    'scrapbook_must_be_private',
  );
});

test('challenge boards are still not available', async () => {
  await fails(db.createBoard(await newUser(), { type: 'challenge' }), 'type_not_available');
});

test('quick match never finds a scrapbook', async () => {
  // The only open boards are scrapbooks.
  await db.createBoard(await newUser(), { type: 'scrapbook' });
  await fails(
    db.as(await newUser(), 'select * from public.quick_match()'),
    'no_board_available',
  );
});

test('voice and drawing work on a scrapbook', async () => {
  const { admin, member, board } = await setUp();
  await db.saveStrokes(member, board, 2);
  const rows = await db.as(admin, 'select * from public.voice_access($1)', [board.id]);
  assert.equal(rows.length, 1);
});

// --- Adding ----------------------------------------------------------------

test('a member adds a note; everyone on the board reads it', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem({ x: 100.5, y: 200, scale: 1.5, rotation: -0.5 });
  const row = await db.upsertItem(member, board, item);

  assert.equal(row.id, item.id);
  assert.equal(row.board_id, board.id);
  assert.equal(row.author_id, member);
  assert.equal(row.x, 100.5);
  assert.equal(row.rotation, -0.5);
  assert.equal(row.version, 1);
  assert.deepEqual(row.payload, item.payload);
  assert.deepEqual((await items(admin, board)).map((i) => i.id), [item.id]);
});

test('an image needs its uploaded file', async () => {
  const { admin, member, board } = await setUp();
  const item = imageItem(board);
  await fails(db.upsertItem(member, board, item), 'media_missing');
  await db.upload(admin, item.payload.path);
  // Someone else's file does not count.
  await fails(db.upsertItem(member, board, item), 'media_missing');
  assert.equal((await db.upsertItem(admin, board, item)).kind, 'image');
});

test('repeating a request does not add or change anything', async () => {
  const { member, board } = await setUp();
  const item = textItem();
  const first = await db.upsertItem(member, board, item);
  const second = await db.upsertItem(member, board, item);
  assert.deepEqual(second, first);
  assert.equal((await items(member, board)).length, 1);
});

test('new items go on top', async () => {
  const { admin, member, board } = await setUp();
  const a = await db.upsertItem(member, board, textItem());
  const b = await db.addImage(admin, board);
  const c = await db.upsertItem(member, board, textItem());
  assert.deepEqual((await items(member, board)).map((i) => i.id), [a.id, b.id, c.id]);
});

test('an id cannot be reused on another board', async () => {
  const { admin, board } = await setUp();
  const other = await db.createBoard(admin, { type: 'scrapbook' });
  const item = textItem();
  await db.upsertItem(admin, board, item);
  await fails(db.upsertItem(admin, other, item), 'item_id_conflict');
});

// --- Validation ------------------------------------------------------------

test('malformed items are refused', async () => {
  const { member, board } = await setUp();
  const text = (payload) => textItem({ payload });
  const cases = {
    'not an object': [],
    'bad id': textItem({ id: 'nope' }),
    'unknown kind': textItem({ kind: 'sticker' }),
    'no kind': textItem({ kind: undefined }),
    'x outside': textItem({ x: 1080.5 }),
    'y outside': textItem({ y: -1 }),
    'x as text': textItem({ x: '5' }),
    'no y': textItem({ y: undefined }),
    'too small': textItem({ scale: 0.05 }),
    'too big': textItem({ scale: 11 }),
    'turned too far': textItem({ rotation: 4 }),
    'version 0': textItem({ version: 0 }),
    'fractional version': textItem({ version: 1.5 }),
    'no payload': { ...textItem(), payload: null },
    'empty text': text({ text: '' }),
    'only spaces': text({ text: ' \n ' }),
    'too long': text({ text: 'ا'.repeat(201) }),
    'control character': text({ text: 'a\u0007b' }),
    'text as number': text({ text: 5 }),
    'bad color': text({ color: 'red' }),
    'lower case color': text({ color: '#ff00aa' }),
    'bad size': text({ size: 'huge' }),
    'paper as text': text({ paper: 'yes' }),
    'extra key': text({ html: '<b>' }),
  };
  for (const [name, item] of Object.entries(cases)) {
    await fails(db.upsertItem(member, board, item), 'invalid_item', name);
  }
  assert.equal((await items(member, board)).length, 0);
});

test('malformed images are refused', async () => {
  const { member, board } = await setUp();
  const other = await db.createBoard(member, { type: 'scrapbook' });
  const id = crypto.randomUUID();
  const image = (payload) => imageItem(board, { id, payload });
  const cases = {
    'another board': image({ path: `${other.id}/${id}.jpg` }),
    'another item': image({ path: `${board.id}/${crypto.randomUUID()}.jpg` }),
    'another type': image({ path: `${board.id}/${id}.png` }),
    'a URL': image({ path: 'https://example.com/a.jpg' }),
    'no path': image({ path: undefined }),
    'too wide': image({ width: 1601 }),
    'no height': image({ height: undefined }),
    'fractional size': image({ height: 10.5 }),
    'size as text': image({ width: '10' }),
    'extra key': image({ caption: 'hi' }),
  };
  for (const [name, item] of Object.entries(cases)) {
    await fails(db.upsertItem(member, board, item), 'invalid_item', name);
  }
});

test('200 characters fit, counted as characters and not bytes', async () => {
  const { member, board } = await setUp();
  for (const letter of ['a', 'ا', '🌸']) {
    const item = textItem({ payload: { text: letter.repeat(200) } });
    assert.equal((await db.upsertItem(member, board, item)).version, 1);
  }
  await db.upsertItem(member, board, textItem({ payload: { text: 'a\nb' } }));
});

// --- Changing --------------------------------------------------------------

test('any member moves, scales and turns any item', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  await db.upsertItem(admin, board, item);
  const moved = await db.upsertItem(member, board, {
    ...item,
    x: 10,
    scale: 2,
    rotation: 1,
    version: 2,
  });
  assert.equal(moved.x, 10);
  assert.equal(moved.scale, 2);
  assert.equal(moved.rotation, 1);
  assert.equal(moved.version, 2);
  assert.equal(moved.author_id, admin);
});

test('the last write wins and stale writes are ignored', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  await db.upsertItem(admin, board, item);
  // Both know version 1 and write at the same time.
  await db.upsertItem(admin, board, { ...item, x: 1, version: 2 });
  const last = await db.upsertItem(member, board, { ...item, x: 2, version: 2 });
  assert.equal(last.x, 2);
  assert.equal(last.version, 3);
  // Still knows version 1.
  const stale = await db.upsertItem(admin, board, { ...item, x: 3, version: 2 });
  assert.equal(stale.x, 2);
  assert.equal(stale.version, 3);
});

test('a huge version does not make an item unchangeable', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  await db.upsertItem(admin, board, item);
  const row = await db.upsertItem(member, board, { ...item, x: 1, version: 2000000000 });
  assert.equal(row.version, 2);
});

test('only the author changes the text', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  await db.upsertItem(member, board, item);
  const edited = { ...item, version: 2, payload: { ...item.payload, text: 'new' } };
  await fails(db.upsertItem(admin, board, edited), 'not_item_author');
  assert.equal((await db.upsertItem(member, board, edited)).payload.text, 'new');
});

test('the kind and the file of an item never change', async () => {
  const { member, board } = await setUp();
  const row = await db.addImage(member, board);
  const image = imageItem(board, { id: row.id, version: 2 });
  await fails(
    db.upsertItem(member, board, textItem({ id: row.id, version: 2 })),
    'invalid_item',
  );
  await fails(
    db.upsertItem(member, board, {
      ...image,
      payload: { ...image.payload, path: `${board.id}/${row.id}.webp` },
    }),
    'invalid_item',
  );
});

// --- Order -----------------------------------------------------------------

test('items go to the front and to the back', async () => {
  const { admin, member, board } = await setUp();
  const [a, b, c] = [textItem(), textItem(), textItem()];
  for (const item of [a, b, c]) await db.upsertItem(admin, board, item);
  const order = async () => (await items(member, board)).map((i) => i.id);

  const front = await reorder(member, board, a.id, 'front');
  assert.equal(front.version, 2);
  assert.deepEqual(await order(), [b.id, c.id, a.id]);
  await reorder(member, board, c.id, 'back');
  assert.deepEqual(await order(), [c.id, b.id, a.id]);
  // Already there.
  assert.equal((await reorder(member, board, a.id, 'front')).version, 2);

  await fails(reorder(member, board, a.id, 'up'), 'invalid_item');
  await fails(reorder(member, board, crypto.randomUUID(), 'front'), 'item_not_found');
});

// --- Deleting --------------------------------------------------------------

test('authors and admins delete, other members do not', async () => {
  const { admin, member, board } = await setUp();
  const own = await db.upsertItem(member, board, textItem());
  const second = await db.upsertItem(member, board, textItem());
  const foreign = await db.upsertItem(admin, board, textItem());

  assert.equal(await remove(member, board, own.id), true);
  assert.equal(await remove(admin, board, second.id), true);
  await fails(remove(member, board, foreign.id), 'not_item_author');
  // Deleting again is not an error.
  assert.equal(await remove(member, board, own.id), false);
  assert.deepEqual((await items(member, board)).map((i) => i.id), [foreign.id]);
});

test('a deleted item does not come back with a late save', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  await db.upsertItem(member, board, item);
  await remove(admin, board, item.id);
  await fails(
    db.upsertItem(member, board, { ...item, x: 5, version: 2 }),
    'item_deleted',
  );
});

// --- Limits ----------------------------------------------------------------

test('a board holds 20 images and 100 items', async () => {
  const { admin, member, board } = await setUp();
  for (let i = 0; i < 20; i++) await db.addImage(i % 2 ? admin : member, board);

  // The file is there, e.g. from two uploads at the same moment.
  const extra = imageItem(board);
  await db.sql(
    `insert into storage.objects (bucket_id, name, owner_id) values ('board-media', $1, $2)`,
    [extra.payload.path, member],
  );
  await fails(db.upsertItem(member, board, extra), 'board_image_limit');

  let last;
  for (let i = 0; i < 80; i++) last = await db.upsertItem(member, board, textItem());
  await fails(db.upsertItem(member, board, textItem()), 'board_item_limit');

  // A full board can still be changed, and deleting makes room.
  await remove(member, board, last.id);
  await db.upsertItem(member, board, textItem());
  assert.equal((await items(admin, board)).length, 100);
});

// --- Access ----------------------------------------------------------------

test('strangers and guests can do nothing', async () => {
  const { member, stranger, board } = await setUp();
  const item = textItem();
  await db.upsertItem(member, board, item);

  await fails(items(stranger, board), 'not_a_member');
  await fails(db.upsertItem(stranger, board, textItem()), 'not_a_member');
  await fails(
    db.upsertItem(stranger, board, { ...item, x: 1, version: 2 }),
    'not_a_member',
  );
  await fails(reorder(stranger, board, item.id, 'front'), 'not_a_member');
  await fails(remove(stranger, board, item.id), 'not_a_member');
  await fails(items(member, { id: crypto.randomUUID() }), 'not_a_member');
  assert.deepEqual(await db.as(stranger, 'select * from public.board_items'), []);

  for (const call of [
    'select * from public.board_items',
    `select * from public.get_board_items('${board.id}')`,
    `select public.delete_board_item('${board.id}', '${item.id}')`,
  ]) {
    await assert.rejects(db.asGuest(call), /permission denied/, call);
  }
});

test('members read the table but only write through the functions', async () => {
  const { member, board } = await setUp();
  const row = await db.upsertItem(member, board, textItem());
  const rows = await db.as(member, 'select id from public.board_items');
  assert.deepEqual(rows, [{ id: row.id }]);
  for (const statement of [
    `update public.board_items set x = 1 where id = '${row.id}'`,
    `delete from public.board_items where id = '${row.id}'`,
    `insert into public.board_items select * from public.board_items`,
    'select * from public.board_item_deletions',
  ]) {
    await assert.rejects(db.as(member, statement), /permission denied/, statement);
  }
});

test('items only exist on scrapbook boards', async () => {
  const user = await newUser();
  const board = await db.createBoard(user);
  await fails(db.upsertItem(user, board, textItem()), 'items_not_available');
});

test('a finished board is read-only', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  await db.upsertItem(member, board, item);
  await finish(board);

  await fails(db.upsertItem(member, board, textItem()), 'board_closed');
  await fails(db.upsertItem(member, board, { ...item, x: 1, version: 2 }), 'board_closed');
  await fails(reorder(member, board, item.id, 'front'), 'board_closed');
  await fails(remove(admin, board, item.id), 'board_closed');
  assert.equal((await items(member, board)).length, 1);
});

test('a board without activity for 7 days is closed too', async () => {
  const { member, board } = await setUp();
  await db.sql(
    `update public.boards set last_activity_at = now() - interval '8 days' where id = $1`,
    [board.id],
  );
  await fails(db.upsertItem(member, board, textItem()), 'board_closed');
});

test('every change counts as activity', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  const changes = {
    add: () => db.upsertItem(member, board, item),
    move: () => db.upsertItem(admin, board, { ...item, x: 1, version: 2 }),
    delete: () => remove(member, board, item.id),
  };
  for (const [name, change] of Object.entries(changes)) {
    await db.sql(
      `update public.boards set last_activity_at = now() - interval '1 day' where id = $1`,
      [board.id],
    );
    await change();
    const { last_activity_at: at } = await boardRow(board);
    assert.ok(Date.now() - at.getTime() < 60_000, name);
  }
});

test('housekeeping forgets deletions after a day', async () => {
  const { member, board } = await setUp();
  const [old, recent] = [textItem(), textItem()];
  for (const item of [old, recent]) {
    await db.upsertItem(member, board, item);
    await remove(member, board, item.id);
  }
  await db.sql(
    `update public.board_item_deletions
     set deleted_at = now() - interval '25 hours' where item_id = $1`,
    [old.id],
  );
  await db.sql('select public.expire_inactive_boards()');
  const left = await db.sql(
    'select item_id from public.board_item_deletions where item_id in ($1, $2)',
    [old.id, recent.id],
  );
  assert.deepEqual(left, [{ item_id: recent.id }]);
});
