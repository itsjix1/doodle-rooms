import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import { imageItem, TestDatabase, textItem } from './harness.mjs';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

// Files of earlier tests would show up in the cleanup.
beforeEach(async () => {
  await db.sql('delete from public.boards');
  await db.sql(`select set_config('storage.allow_delete_query', 'true', false)`);
  await db.sql('delete from storage.objects');
  await db.sql(`select set_config('storage.allow_delete_query', 'false', false)`);
});

const newUser = () => db.signUp(`snapper_${++userCount}`);

const setUp = async () => {
  const [admin, member, stranger] = [await newUser(), await newUser(), await newUser()];
  const board = await db.createBoard(admin, { type: 'scrapbook' });
  await db.join(member, board, { order: 1 });
  return { admin, member, stranger, board };
};

const newPath = (board, extension = 'jpg') =>
  `${board.id}/${crypto.randomUUID()}.${extension}`;

const refused = (promise, message) =>
  assert.rejects(promise, /row-level security/, message);

const deleteItem = (userId, board, id) =>
  db.as(userId, 'select public.delete_board_item($1, $2)', [board.id, id]);

const cleanup = async (limit = 500) =>
  (
    await db.asService('select public.media_cleanup_batch($1) as name', [limit])
  ).map((row) => row.name);

const age = (name, interval) =>
  db.sql(
    'update storage.objects set created_at = now() - $2::interval where name = $1',
    [name, interval],
  );

// --- Bucket ----------------------------------------------------------------

test('the bucket is private, 2 MB, JPEG and WebP only', async () => {
  const [bucket] = await db.sql(`select * from storage.buckets where id = 'board-media'`);
  assert.equal(bucket.public, false);
  assert.equal(Number(bucket.file_size_limit), 2 * 1024 * 1024);
  assert.deepEqual(bucket.allowed_mime_types, ['image/jpeg', 'image/webp']);
});

// --- Uploading -------------------------------------------------------------

test('members upload into the folder of their board', async () => {
  const { admin, member, board } = await setUp();
  await db.upload(member, newPath(board));
  await db.upload(admin, newPath(board, 'webp'));
});

test('strangers and guests do not upload', async () => {
  const { stranger, board } = await setUp();
  await refused(db.upload(stranger, newPath(board)));
  await assert.rejects(
    db.asGuest(
      `insert into storage.objects (bucket_id, name) values ('board-media', $1)`,
      [newPath(board)],
    ),
  );
});

test('a removed member does not upload or read any more', async () => {
  const { admin, member, board } = await setUp();
  const path = await db.upload(member, newPath(board));
  await db.as(admin, 'select public.remove_member($1, $2)', [board.id, member]);
  await refused(db.upload(member, newPath(board)));
  assert.deepEqual(await db.readFile(member, path), []);
});

test('only well-formed names are accepted', async () => {
  const { member, board } = await setUp();
  const id = crypto.randomUUID();
  for (const name of [
    `${id}.jpg`,
    `${board.id}/${id}`,
    `${board.id}/${id}.png`,
    `${board.id}/${id}.jpg.exe`,
    `${board.id}/photo.jpg`,
    `${board.id}/${id}/${id}.jpg`,
    `${board.id}/../${board.id}/${id}.jpg`,
    `${board.id.toUpperCase()}/${id}.jpg`,
    `${board.id}/${id}.jpg\n`,
    `/${board.id}/${id}.jpg`,
  ]) {
    await refused(db.upload(member, name), JSON.stringify(name));
  }
});

test('other buckets stay closed', async () => {
  const { member, board } = await setUp();
  await db.sql(
    `insert into storage.buckets (id, name) values ('other', 'other') on conflict do nothing`,
  );
  await refused(db.upload(member, newPath(board), { bucket: 'other' }));
});

test('free boards take no files', async () => {
  const user = await newUser();
  const board = await db.createBoard(user);
  await refused(db.upload(user, newPath(board)));
});

test('finished and inactive boards take no files', async () => {
  const { member, board } = await setUp();
  const path = await db.upload(member, newPath(board));
  await db.sql(
    `update public.boards set last_activity_at = now() - interval '8 days' where id = $1`,
    [board.id],
  );
  await refused(db.upload(member, newPath(board)));
  await db.sql(
    `update public.boards set status = 'finished', finished_at = now() where id = $1`,
    [board.id],
  );
  await refused(db.upload(member, newPath(board)));
  // Members still see the images of a closed board.
  assert.equal((await db.readFile(member, path)).length, 1);
});

test('the image limit also holds for uploads', async () => {
  const { admin, member, board } = await setUp();
  let image;
  for (let i = 0; i < 18; i++) image = await db.addImage(admin, board);
  // Uploaded, with the items still to come.
  await db.upload(member, newPath(board));
  await db.upload(member, newPath(board));
  await refused(db.upload(member, newPath(board)));

  // A deleted image makes room, even while its file is still there.
  await deleteItem(admin, board, image.id);
  await db.upload(member, newPath(board));

  // Another board is not affected.
  const other = await db.createBoard(admin, { type: 'scrapbook' });
  await db.upload(admin, newPath(other));
});

test('adding and deleting in a loop does not fill the bucket', async () => {
  const { member, board } = await setUp();
  for (let i = 0; i < 60; i++) {
    const image = await db.addImage(member, board);
    await deleteItem(member, board, image.id);
  }
  await refused(db.upload(member, newPath(board)));
});

test('the file of a deleted item cannot be uploaded again', async () => {
  const { member, board } = await setUp();
  const image = await db.addImage(member, board);
  await deleteItem(member, board, image.id);
  assert.deepEqual(await db.removeFile(member, image.payload.path), [image.payload.path]);
  await refused(db.upload(member, image.payload.path));
});

// --- Reading, changing, deleting -------------------------------------------

test('only members read the files', async () => {
  const { admin, member, stranger, board } = await setUp();
  const path = await db.upload(member, newPath(board));
  assert.equal((await db.readFile(admin, path)).length, 1);
  assert.equal((await db.readFile(member, path)).length, 1);
  assert.deepEqual(await db.readFile(stranger, path), []);
  assert.deepEqual(await db.asGuest('select name from storage.objects'), []);
});

test('nobody changes a file', async () => {
  const { admin, member, board } = await setUp();
  const path = await db.upload(member, newPath(board));
  for (const user of [admin, member]) {
    const rows = await db.as(
      user,
      `update storage.objects set metadata = '{}' where name = $1 returning name`,
      [path],
    );
    assert.deepEqual(rows, []);
  }
});

test('the uploader and admins delete files, others do not', async () => {
  const { admin, member, stranger, board } = await setUp();
  const own = await db.upload(member, newPath(board));
  const second = await db.upload(member, newPath(board));
  const foreign = await db.upload(admin, newPath(board));

  assert.deepEqual(await db.removeFile(stranger, own), []);
  assert.deepEqual(await db.removeFile(member, foreign), []);
  assert.deepEqual(await db.removeFile(member, own), [own]);
  assert.deepEqual(await db.removeFile(admin, second), [second]);
});

// --- Cleanup ---------------------------------------------------------------

test('lists files of deleted items at once and keeps the others', async () => {
  const { admin, member, board } = await setUp();
  const kept = await db.addImage(member, board);
  const deleted = await db.addImage(member, board);
  await age(kept.payload.path, '3 days');
  assert.deepEqual(await cleanup(), []);

  await deleteItem(admin, board, deleted.id);
  assert.deepEqual(await cleanup(), [deleted.payload.path]);
});

test('lists files without an item after an hour', async () => {
  const { member, board } = await setUp();
  const path = await db.upload(member, newPath(board));
  assert.deepEqual(await cleanup(), []);
  await age(path, '59 minutes');
  assert.deepEqual(await cleanup(), []);
  await age(path, '61 minutes');
  assert.deepEqual(await cleanup(), [path]);
});

test('lists the files of deleted boards', async () => {
  const user = await newUser();
  const board = await db.createBoard(user, { type: 'scrapbook' });
  const image = await db.addImage(user, board);
  await db.sql('delete from public.boards where id = $1', [board.id]);
  assert.deepEqual(await cleanup(), [image.payload.path]);
});

test('still finds a file after its deletion was forgotten', async () => {
  const { member, board } = await setUp();
  const image = await db.addImage(member, board);
  await deleteItem(member, board, image.id);
  await age(image.payload.path, '2 days');
  await db.sql(`update public.board_item_deletions set deleted_at = now() - interval '2 days'`);
  await db.sql('select public.expire_inactive_boards()');
  assert.deepEqual(await cleanup(), [image.payload.path]);
});

test('goes through many files in batches, oldest first', async () => {
  const { member, board } = await setUp();
  const paths = [];
  for (let i = 0; i < 3; i++) {
    const path = await db.upload(member, newPath(board));
    await age(path, `${10 - i} hours`);
    paths.push(path);
  }
  assert.deepEqual(await cleanup(2), paths.slice(0, 2));
  // A limit that makes no sense still works.
  assert.equal((await cleanup(0)).length, 1);
  assert.equal((await cleanup(null)).length, 3);
});

test('only the secret key may list files for cleanup', async () => {
  const user = await newUser();
  const call = 'select public.media_cleanup_batch(1)';
  await assert.rejects(db.as(user, call), /permission denied/);
  await assert.rejects(db.asGuest(call), /permission denied/);
});

// --- Account deletion ------------------------------------------------------

test('deleting an account removes its images and keeps its notes', async () => {
  const { admin, member, board } = await setUp();
  const image = await db.addImage(member, board);
  const foreign = await db.addImage(admin, board);
  const note = await db.upsertItem(member, board, textItem());

  await db.as(member, 'select public.delete_my_account()');

  const rows = await db.as(admin, 'select * from public.get_board_items($1)', [board.id]);
  assert.deepEqual(
    rows.map((row) => [row.id, row.author_id]),
    [
      [foreign.id, admin],
      [note.id, null],
    ],
  );
  assert.deepEqual(await cleanup(), [image.payload.path]);
});

test('images on a board the user left are removed too', async () => {
  const { admin, member, board } = await setUp();
  const image = await db.addImage(member, board);
  await db.as(member, 'select public.leave_board($1)', [board.id]);
  await db.as(member, 'select public.delete_my_account()');
  assert.deepEqual(
    await db.as(admin, 'select * from public.get_board_items($1)', [board.id]),
    [],
  );
  assert.deepEqual(await cleanup(), [image.payload.path]);
});

test('boards of a deleted account leave no files behind', async () => {
  const user = await newUser();
  const board = await db.createBoard(user, { type: 'scrapbook' });
  const image = await db.addImage(user, board);
  await db.as(user, 'select public.delete_my_account()');
  assert.deepEqual(await cleanup(), [image.payload.path]);
});

test('deleting a user from the dashboard does the same', async () => {
  const { admin, member, board } = await setUp();
  const image = await db.addImage(member, board);
  const note = await db.upsertItem(member, board, textItem());
  await db.sql('delete from auth.users where id = $1', [member]);
  const rows = await db.as(admin, 'select id from public.get_board_items($1)', [board.id]);
  assert.deepEqual(rows, [{ id: note.id }]);
  assert.deepEqual(await cleanup(), [image.payload.path]);
});

test('a note without an author can still be moved, and deleted by admins', async () => {
  const { admin, member, board } = await setUp();
  const item = textItem();
  await db.upsertItem(admin, board, item);
  await db.sql('update public.board_items set author_id = null where id = $1', [item.id]);
  const moved = await db.upsertItem(member, board, { ...item, x: 7, version: 2 });
  assert.equal(moved.x, 7);
  await assert.rejects(deleteItem(member, board, item.id), { message: 'not_item_author' });
  await deleteItem(admin, board, item.id);
});

test('an image cannot use the file of someone who left', async () => {
  const { admin, member, board } = await setUp();
  const item = imageItem(board);
  await db.upload(member, item.payload.path);
  await assert.rejects(db.upsertItem(admin, board, item), { message: 'media_missing' });
});
