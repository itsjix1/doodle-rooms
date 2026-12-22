-- Brushes: a pen stroke can name one of the brushes its author unlocked.
--
-- A stroke with a brush is still a stroke of the pen. It has one more key:
--
--   { "id", "tool": "pen", "color", "width", "points",
--     "brush": "brush_dashes" }
--
-- App versions that do not know brushes ignore the key and draw a normal pen
-- line. A new value of "tool" would keep them from opening the board. That is
-- also why the markers and the eraser have no brushes.
--
-- The functions that return strokes now have a brush column, null for a plain
-- stroke. Drawn avatars have no brushes: set_avatar() refuses unknown keys, as
-- before.
--
-- New error code (SQLSTATE P0001, code as the message):
--
--   brush_locked   the caller has not unlocked the brush of a stroke, or there
--                  is no such brush. Nothing of the request is saved.
--
-- and, as before: invalid_stroke for a brush that is no text or not on a pen
-- stroke.

alter table public.board_strokes
  -- No reference to public.rewards: a drawing stays as it is.
  add column brush text,
  add constraint board_strokes_brush_check
    check (
      brush is null
      or (tool = 'pen' and brush ~ '^brush_[a-z_]{1,30}$')
    );

comment on column public.board_strokes.brush is
  'Brush of a pen stroke, see public.rewards; null for a plain one.';

-- As in *_create_board_strokes.sql, plus the brush. A null is no brush.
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
    when jsonb_typeof(p_stroke -> 'width') is distinct from 'number' then false
    when (p_stroke ->> 'width')::numeric not between 1 and 80 then false
    else public.board_stroke_points_valid(p_stroke -> 'points')
  end;
$$;

revoke execute on function public.board_stroke_json_valid(jsonb) from public, anon, authenticated;

-- As in *_challenge_strokes.sql, plus the brush and the check that the author
-- has unlocked it. Used by save_strokes() and save_round_strokes().
create or replace function public.insert_board_strokes(
  p_board_id uuid,
  p_user_id uuid,
  p_round_id uuid,
  p_drawing_id uuid,
  p_strokes jsonb
)
returns table (id uuid, seq bigint)
language plpgsql
volatile
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  c_board_limit constant int := 20000;
  v_ids uuid[];
  v_inserted int;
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

  insert into public.board_strokes (
    id, board_id, round_id, drawing_id, author_id, tool, brush, color, width, points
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
    e.value -> 'points'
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
  select s.id, s.seq
  from public.board_strokes s
  where s.board_id = p_board_id and s.id = any (v_ids)
  order by s.seq;
end;
$$;

revoke execute on function public.insert_board_strokes(uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------
-- The columns of a function can only change by creating it again. Everything
-- else is as in *_challenge_strokes.sql and *_community_posts.sql.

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
  brush text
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
         s.created_at, s.brush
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
  brush text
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
         s.points, s.brush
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
  brush text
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
    select s.id, s.seq, s.tool, s.color, s.width, s.points, s.brush
    from public.board_strokes s
    where s.board_id = v_post.board_id
      and s.round_id is null
      and s.seq > coalesce(p_after_seq, 0)
    order by s.seq
    limit v_limit;
  else
    return query
    select s.id, s.seq, s.tool, s.color, s.width, s.points, s.brush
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
