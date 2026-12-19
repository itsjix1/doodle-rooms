-- New boards get 8-character codes.
--
-- 31^8 codes instead of 31^6, so guessing one is about a thousand times
-- harder. Boards that exist keep their 6-character code, and joining works
-- with both: join_board_by_code() compares the whole code and needs no change.

alter table public.boards drop constraint boards_code_format;
alter table public.boards
  -- 6 or 8 characters without the look-alikes 0, O, 1, I and L.
  add constraint boards_code_format
    check (code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}([ABCDEFGHJKMNPQRSTUVWXYZ23456789]{2})?$');

-- Only the length changed since *_create_boards.sql.
create or replace function public.generate_board_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  c_length constant int := 8;
  c_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';  -- 31
  -- Bytes of a version 4 UUID that are fully random (6 and 8 carry the
  -- version and variant bits).
  c_random_bytes constant int[] := array[0, 1, 2, 3, 4, 5, 7, 9, 10, 11, 12, 13, 14, 15];
  v_code text := '';
  v_bytes bytea;
  v_byte int;
  i int;
begin
  while char_length(v_code) < c_length loop
    v_bytes := uuid_send(gen_random_uuid());
    foreach i in array c_random_bytes loop
      v_byte := get_byte(v_bytes, i);
      -- 248 = 8 * 31: dropping 248-255 removes the modulo bias.
      if v_byte < 248 then
        v_code := v_code || substr(c_alphabet, v_byte % 31 + 1, 1);
        exit when char_length(v_code) = c_length;
      end if;
    end loop;
  end loop;
  return v_code;
end;
$$;

revoke execute on function public.generate_board_code() from public, anon, authenticated;
