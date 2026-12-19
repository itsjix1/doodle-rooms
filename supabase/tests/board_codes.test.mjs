import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';

import { TestDatabase } from './harness.mjs';

const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

let db;
let userCount = 0;

before(async () => {
  db = await TestDatabase.create();
});
after(() => db.close());

const newUser = () => db.signUp(`coder_${++userCount}`);

const join = async (userId, code) =>
  (await db.as(userId, 'select public.join_board_by_code($1) as body', [code]))[0]
    .body;

test('new boards get 8 characters of the unambiguous alphabet', async () => {
  const board = await db.createBoard(await newUser());
  assert.match(board.code, new RegExp(`^[${alphabet}]{8}$`));
});

test('generated codes use the whole alphabet and do not repeat', async () => {
  const rows = await db.sql(
    'select public.generate_board_code() as code from generate_series(1, 2000)',
  );
  const codes = rows.map((row) => row.code);
  assert.ok(codes.every((code) => code.length === 8));
  assert.equal(new Set(codes).size, codes.length);
  assert.deepEqual([...new Set(codes.join(''))].sort().join(''), [...alphabet].sort().join(''));
});

test('8-character codes join, however they are typed', async () => {
  const board = await db.createBoard(await newUser());
  const typed = `${board.code.slice(0, 4)}-${board.code.slice(4)}`.toLowerCase();
  assert.equal((await join(await newUser(), typed)).id, board.id);
});

test('boards with 6-character codes keep working', async () => {
  const board = await db.createBoard(await newUser());
  await db.sql(`update public.boards set code = 'ABC234' where id = $1`, [board.id]);
  assert.equal((await join(await newUser(), 'ABC-234')).id, board.id);
});

test('a 6-character part of an 8-character code does not join', async () => {
  const board = await db.createBoard(await newUser());
  const answer = await join(await newUser(), board.code.slice(0, 6));
  assert.equal(answer.message, 'board_not_found');
});

test('other lengths and ambiguous characters are not valid codes', async () => {
  const board = await db.createBoard(await newUser());
  for (const code of ['ABCDE', 'ABCD234', 'ABCD23456', 'ABCD234O', 'abcd2345']) {
    await assert.rejects(
      db.sql('update public.boards set code = $1 where id = $2', [code, board.id]),
      /boards_code_format/,
      code,
    );
  }
});
