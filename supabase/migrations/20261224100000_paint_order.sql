-- The painting order of strokes, apart from the order they were saved in.
--
-- seq is given when a stroke is saved, and was the painting order as well: the
-- strokes of whoever saved first ended up under those of the others, however
-- they had been drawn. Now a stroke has a paint_order, which the app gives it
-- when it is finished: one more than the highest it knows on that canvas. A
-- drawing is painted by (paint_order, id). Two strokes only have the same
-- paint_order when neither author had seen the other's yet, or when they are
-- the pieces of one long line, whose ids follow each other.
--
-- seq stays what it was for paging and for finding what is new: every function
-- still returns strokes by seq, and whoever paints them sorts them.
--
-- Existing strokes get their seq as paint_order, so old drawings look the same.
--
-- A canvas is a board without rounds, a team round, or one drawing of a versus
-- round. A stroke in p_strokes may have one more key:
--
--   { "id", "tool", "color", "width", "points", "brush",
--     "paint_order": 17 }
--
--   - Without it, or with null (apps up to 1.3.1), the strokes go on top, in
--     the order of the array: the highest on the canvas + 1, + 2, ...
--   - A value more than 1000000 above the highest on the canvas is lowered to
--     about that. A board holds 20000 strokes, so nobody can bring it anywhere
--     near a number that an app or the column cannot hold.
--   - Anything but a whole number from 1 on is refused: invalid_stroke.
--
-- save_strokes() and save_round_strokes() return the paint_order next to id and
-- seq. A stroke that was saved before keeps the one it has.
--
-- In a versus round the numbers come from the caller's own drawing only: they
-- say nothing about what the others draw.

alter table public.board_strokes add column paint_order bigint;

update public.board_strokes set paint_order = seq;

alter table public.board_strokes
  alter column paint_order set not null,
  add constraint board_strokes_paint_order_check check (paint_order >= 1);

comment on column public.board_strokes.paint_order is
  'Strokes of a canvas are painted by (paint_order, id). seq is only the order they were saved in.';

-- For the highest one of a canvas.
create index board_strokes_board_paint_order_idx
  on public.board_strokes (board_id, paint_order)
  where round_id is null;
create index board_strokes_round_paint_order_idx
  on public.board_strokes (round_id, paint_order)
  where round_id is not null;

-- ---------------------------------------------------------------------------
-- Saving
-- ---------------------------------------------------------------------------

-- As in *_brushes.sql, plus the paint_order. A null is none.
create or replace function public.board_stroke_json_valid(p_stroke jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p_stroke is null or jsonb_typeof(p_stroke) <> 'object' then false
    when coalesce(p_stroke ->> 'id', '')
      !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      then false
    when coalesce(p_stroke ->> 'tool', '') not in ('pen', 'marker', 'eraser')
      then false
    when p_stroke ->> 'tool' <> 'eraser'
      and (jsonb_typeof(p_stroke -> 'color') is distinct from 'string'
        or p_stroke ->> 'color' !~ '^#[0-9A-Fa-f]{6}$')
      then false
    when p_stroke ->> 'brush' is not null
      and (jsonb_typeof(p_stroke -> 'brush') <> 'string'
        or p_stroke ->> 'tool' <> 'pen'
        or p_stroke ->> 'brush' !~ '^brush_[a-z_]{1,30}$')
      then false
    when p_stroke ->> 'paint_order' is not null
      and jsonb_typeof(p_stroke -> 'paint_order') <> 'number'
      then false
    when p_stroke ->> 'paint_order' is not null
      and ((p_stroke ->> 'paint_order')::numeric < 1
        or trunc((p_stroke ->> 'paint_order')::numeric)
          <> (p_stroke ->> 'paint_order')::numeric)
      then false
    when jsonb_typeof(p_stroke -> 'width') is distinct from 'number' then false
    when (p_stroke ->> 'width')::numeric not between 1 and 80 then false
    else public.board_stroke_points_valid(p_stroke -> 'points')
  end;
$$;

revoke execute on function public.board_stroke_json_valid(jsonb) from public, anon, authenticated;

-- The columns of a function can only change by creating it again. Everything
-- else is as in *_challenge_strokes.sql and *_brushes.sql.

drop function public.save_strokes(uuid, jsonb);
drop function public.save_round_strokes(uuid, jsonb);
drop function public.insert_board_strokes(uuid, uuid, uuid, uuid, jsonb);

create function public.insert_board_strokes(
  p_board_id uuid,
  p_user_id uuid,
  p_round_id uuid,
  p_drawing_id uuid,
  p_strokes jsonb
)
returns table (id uuid, seq bigint, paint_order bigint)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  c_board_limit constant int := 20000;
  c_most_ahead constant bigint := 1000000;
  v_ids uuid[];
  v_inserted int;
  v_highest bigint;
begin
  v_ids := array(
    select (e.value ->> 'id')::uuid from jsonb_array_elements(p_strokes) as e
  );

  if exists (
    select 1 from public.board_strokes s
    where s.id = any (v_ids)
      and (
        s.board_id <> p_board_id
        or s.round_id is distinct from p_round_id
        or s.drawing_id is distinct from p_drawing_id
      )
  ) then
    raise exception 'stroke_id_conflict' using errcode = 'P0001';
  end if;

  if exists (
    select 1
    from (
      select distinct e.value ->> 'brush' as id
      from jsonb_array_elements(p_strokes) as e
      where e.value ->> 'brush' is not null
    ) as used
    where not public.reward_unlocked(p_user_id, 'brush', used.id)
  ) then
    raise exception 'brush_locked' using errcode = 'P0001';
  end if;

  -- The caller has locked the board: nobody else adds strokes now.
  if p_round_id is null then
    select max(s.paint_order) into v_highest
    from public.board_strokes s
    where s.board_id = p_board_id and s.round_id is null;
  else
    select max(s.paint_order) into v_highest
    from public.board_strokes s
    where s.round_id = p_round_id
      and s.drawing_id is not distinct from p_drawing_id;
  end if;
  v_highest := coalesce(v_highest, 0);

  insert into public.board_strokes (
    id, board_id, round_id, drawing_id, author_id, tool, brush, color, width,
    points, paint_order
  )
  select
    (e.value ->> 'id')::uuid,
    p_board_id,
    p_round_id,
    p_drawing_id,
    p_user_id,
    e.value ->> 'tool',
    e.value ->> 'brush',
    case when e.value ->> 'tool' = 'eraser' then null else upper(e.value ->> 'color') end,
    (e.value ->> 'width')::real,
    e.value -> 'points',
    case
      when e.value ->> 'paint_order' is null then v_highest + e.ordinality
      -- Lowered ones keep the order they have in the array.
      when (e.value ->> 'paint_order')::numeric > v_highest + c_most_ahead
        then v_highest + c_most_ahead + e.ordinality
      else (e.value ->> 'paint_order')::numeric::bigint
    end
  from jsonb_array_elements(p_strokes) with ordinality as e (value, ordinality)
  -- seq follows the order of the array.
  order by e.ordinality
  on conflict on constraint board_strokes_pkey do nothing;
  get diagnostics v_inserted = row_count;

  if v_inserted > 0 then
    update public.boards b
    set stroke_count = b.stroke_count + v_inserted,
        last_activity_at = now()
    where b.id = p_board_id and b.stroke_count + v_inserted <= c_board_limit;
    if not found then
      -- Rolls the insert back too.
      raise exception 'board_stroke_limit' using errcode = 'P0001';
    end if;
  end if;

  return query
  select s.id, s.seq, s.paint_order
  from public.board_strokes s
  where s.board_id = p_board_id and s.id = any (v_ids)
  order by s.seq;
end;
$$;

revoke execute on function public.insert_board_strokes(uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

create function public.save_strokes(
  p_board_id uuid,
  p_strokes jsonb
)
returns table (id uuid, seq bigint, paint_order bigint)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards;
begin
  perform public.check_strokes_argument(p_strokes);

  -- Locks the board so concurrent saves count strokes one after the other.
  -- No key update: the inserts only need a key share lock on it.
  select b.* into v_board
  from public.boards b
  where b.id = p_board_id
  for no key update;

  -- The same error for a missing board and someone else's board, so ids of
  -- other boards cannot be probed.
  if not found or not exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;
  if not public.board_is_live(v_board.status, v_board.last_activity_at) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;
  if v_board.type = 'challenge' then
    raise exception 'type_not_available' using errcode = 'P0001';
  end if;

  return query
  select * from public.insert_board_strokes(
    p_board_id, v_user_id, null, null, p_strokes
  );
end;
$$;

revoke execute on function public.save_strokes(uuid, jsonb) from public, anon;
grant execute on function public.save_strokes(uuid, jsonb) to authenticated;

create function public.save_round_strokes(
  p_round_id uuid,
  p_strokes jsonb
)
returns table (id uuid, seq bigint, paint_order bigint)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds;
  v_drawing_id uuid;
begin
  perform public.check_strokes_argument(p_strokes);
  v_round := public.lock_challenge_round(p_round_id, v_user_id);

  if v_round.started_at is null then
    raise exception 'round_not_drawing' using errcode = 'P0001';
  end if;
  -- Whatever the phase: someone else's app may have asked for the reveal
  -- within those seconds.
  if now() > v_round.ends_at + public.challenge_save_grace() then
    raise exception 'round_time_over' using errcode = 'P0001';
  end if;

  if v_round.mode = 'versus' and jsonb_array_length(p_strokes) > 0 then
    select d.id into v_drawing_id
    from public.challenge_drawings d
    where d.round_id = p_round_id and d.author_id = v_user_id;
    if not found then
      insert into public.challenge_drawings (round_id, board_id, author_id)
      values (p_round_id, v_round.board_id, v_user_id)
      returning challenge_drawings.id into v_drawing_id;
      perform public.touch_challenge_round(p_round_id);
    end if;
  end if;

  return query
  select * from public.insert_board_strokes(
    v_round.board_id, v_user_id, p_round_id, v_drawing_id, p_strokes
  );
end;
$$;

revoke execute on function public.save_round_strokes(uuid, jsonb) from public, anon;
grant execute on function public.save_round_strokes(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------
-- As in *_brushes.sql, plus the paint_order. Still by seq, for paging.

drop function public.get_board_strokes(uuid, bigint, integer);

create function public.get_board_strokes(
  p_board_id uuid,
  p_after_seq bigint default 0,
  p_limit integer default 1000
)
returns table (
  id uuid,
  seq bigint,
  author_id uuid,
  tool text,
  color text,
  width real,
  points jsonb,
  created_at timestamptz,
  brush text,
  paint_order bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
begin
  if not exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;

  return query
  select s.id, s.seq, s.author_id, s.tool, s.color, s.width, s.points,
         s.created_at, s.brush, s.paint_order
  from public.board_strokes s
  where s.board_id = p_board_id
    and s.round_id is null
    and s.seq > coalesce(p_after_seq, 0)
  order by s.seq
  limit least(greatest(coalesce(p_limit, 1000), 1), 1000);
end;
$$;

revoke execute on function public.get_board_strokes(uuid, bigint, integer) from public, anon;
grant execute on function public.get_board_strokes(uuid, bigint, integer) to authenticated;

drop function public.get_round_strokes(uuid, bigint, integer);

create function public.get_round_strokes(
  p_round_id uuid,
  p_after_seq bigint default 0,
  p_limit integer default 1000
)
returns table (
  id uuid,
  seq bigint,
  drawing_id uuid,
  author_id uuid,
  tool text,
  color text,
  width real,
  points jsonb,
  brush text,
  paint_order bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := public.require_board_user();
  v_public boolean := public.round_strokes_public(p_round_id);
begin
  if not exists (
    select 1
    from public.challenge_rounds r
    join public.board_members m
      on m.board_id = r.board_id and m.user_id = v_user_id
    where r.id = p_round_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;

  return query
  select s.id, s.seq, s.drawing_id, s.author_id, s.tool, s.color, s.width,
         s.points, s.brush, s.paint_order
  from public.board_strokes s
  where s.round_id = p_round_id
    and s.seq > coalesce(p_after_seq, 0)
    and (v_public or s.author_id = v_user_id)
  order by s.seq
  limit least(greatest(coalesce(p_limit, 1000), 1), 1000);
end;
$$;

revoke execute on function public.get_round_strokes(uuid, bigint, integer) from public, anon;
grant execute on function public.get_round_strokes(uuid, bigint, integer) to authenticated;

drop function public.get_post_strokes(uuid, bigint, integer);

create function public.get_post_strokes(
  p_post_id uuid,
  p_after_seq bigint default 0,
  p_limit integer default 1000
)
returns table (
  id uuid,
  seq bigint,
  tool text,
  color text,
  width real,
  points jsonb,
  brush text,
  paint_order bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user_id uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 1000), 1), 1000);
  v_post public.posts;
begin
  select p.* into v_post
  from public.posts p
  where p.id = p_post_id
    and (
      p.status = 'published'
      or (
        p.status in ('hidden', 'removed')
        and exists (
          select 1 from public.post_credits c
          where c.post_id = p.id and c.user_id = v_user_id
        )
      )
    );
  if not found then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;

  if v_post.round_id is null then
    return query
    select s.id, s.seq, s.tool, s.color, s.width, s.points, s.brush,
           s.paint_order
    from public.board_strokes s
    where s.board_id = v_post.board_id
      and s.round_id is null
      and s.seq > coalesce(p_after_seq, 0)
    order by s.seq
    limit v_limit;
  else
    return query
    select s.id, s.seq, s.tool, s.color, s.width, s.points, s.brush,
           s.paint_order
    from public.board_strokes s
    where s.round_id = v_post.round_id
      and s.drawing_id is not distinct from v_post.drawing_id
      and s.seq > coalesce(p_after_seq, 0)
    order by s.seq
    limit v_limit;
  end if;
end;
$$;

revoke execute on function public.get_post_strokes(uuid, bigint, integer) from public;
grant execute on function public.get_post_strokes(uuid, bigint, integer) to anon, authenticated;

notify pgrst, 'reload schema';
