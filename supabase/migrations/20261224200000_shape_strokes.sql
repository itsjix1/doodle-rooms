-- Shapes: straight lines, arrows, rectangles, circles and so on, drawn with the
-- pen or the marker by dragging from one corner to the other.
--
-- A shape is a stroke like any other, with its corners as points. Lines drawn
-- by hand are smoothed when they are painted, which would round the corners off:
-- the column shape says that this one is painted from point to point.
--
-- A stroke in p_strokes may have one more key:
--
--   { "id", "tool", "color", "width", "points", "brush", "paint_order",
--     "shape": true }
--
--   - Without it, or with false, it is a line drawn by hand, as before.
--   - true is for the pen and the marker, and never together with a brush.
--   - Anything else, null included, is refused: invalid_stroke.
--
-- Every function that returns strokes returns it as its last column. Which
-- shape it was is not kept: the points say it all. Apps up to 1.3.1 do not read
-- the column and paint such a stroke like one drawn by hand.
--
-- Who may call what, the limits, the errors, seq and paint_order stay as they
-- are.

alter table public.board_strokes
  add column shape boolean not null default false,
  add constraint board_strokes_shape_check
    check (not shape or (tool in ('pen', 'marker') and brush is null));

comment on column public.board_strokes.shape is
  'Painted from point to point, with its corners, instead of smoothed like a line drawn by hand.';

-- ---------------------------------------------------------------------------
-- Saving
-- ---------------------------------------------------------------------------

-- As in *_paint_order.sql, plus the shape.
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
    when p_stroke -> 'shape' is not null
      and jsonb_typeof(p_stroke -> 'shape') <> 'boolean'
      then false
    when p_stroke ->> 'shape' = 'true'
      and (p_stroke ->> 'tool' = 'eraser' or p_stroke ->> 'brush' is not null)
      then false
    when jsonb_typeof(p_stroke -> 'width') is distinct from 'number' then false
    when (p_stroke ->> 'width')::numeric not between 1 and 80 then false
    else public.board_stroke_points_valid(p_stroke -> 'points')
  end;
$$;

revoke execute on function public.board_stroke_json_valid(jsonb) from public, anon, authenticated;

create or replace function public.insert_board_strokes(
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
    points, paint_order, shape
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
    end,
    coalesce((e.value ->> 'shape')::boolean, false)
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

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------
-- As in *_paint_order.sql, plus the shape. The columns of a function can only
-- change by creating it again.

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
  paint_order bigint,
  shape boolean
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
         s.created_at, s.brush, s.paint_order, s.shape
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
  paint_order bigint,
  shape boolean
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
         s.points, s.brush, s.paint_order, s.shape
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
  paint_order bigint,
  shape boolean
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
           s.paint_order, s.shape
    from public.board_strokes s
    where s.board_id = v_post.board_id
      and s.round_id is null
      and s.seq > coalesce(p_after_seq, 0)
    order by s.seq
    limit v_limit;
  else
    return query
    select s.id, s.seq, s.tool, s.color, s.width, s.points, s.brush,
           s.paint_order, s.shape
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
