-- Avatars: a preset picture or a small drawing, instead of the coloured
-- circle with an initial.
--
-- There are no photos. A preset is the id of one of the designs that the app
-- draws in code. A drawn avatar is a list of strokes on a square canvas of
-- 1080 x 1080 units, painted by the app like the strokes of a board.
-- avatar_color stays: it is what is shown without an avatar, behind a drawn
-- one, and by app versions that do not know avatars.
--
-- Clients change their avatar with set_avatar() only. They have no privilege
-- to update the new columns.
--
-- The functions that return avatar_color now return the avatar too, and the
-- credits of a community post carry it for people who show their name there.
-- App versions that do not know the new fields ignore them.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   invalid_avatar_kind      not none, preset or drawn
--   invalid_avatar_preset    no such preset
--   invalid_avatar_strokes   the drawing is empty or malformed
--   avatar_too_large         more than 200 strokes, 2000 points or 24 KiB
--   user_not_found           reset_avatar(): no such user
--
-- and, as before: not_authenticated, profile_required, not_a_member and those
-- of voice_access().

-- ---------------------------------------------------------------------------
-- Columns
-- ---------------------------------------------------------------------------

-- The limits are written out here instead of calling a function: users may
-- still update other columns of their profile, and would need the privilege to
-- run every function that a check of this table calls.
--
-- The size is that of the jsonb text. Points are pairs of values.
alter table public.profiles
  add column avatar_kind text not null default 'none',
  add column avatar_preset text,
  add column avatar_strokes jsonb,
  add constraint profiles_avatar_kind_check
    check (avatar_kind in ('none', 'preset', 'drawn')),
  add constraint profiles_avatar_fields_check
    check (
      (avatar_preset is not null) = (avatar_kind = 'preset')
      and (avatar_strokes is not null) = (avatar_kind = 'drawn')
    ),
  add constraint profiles_avatar_preset_format
    check (avatar_preset ~ '^[a-z_]{1,30}$'),
  add constraint profiles_avatar_strokes_limits
    check (
      case
        when avatar_strokes is null then true
        when octet_length(avatar_strokes::text) > 24576 then false
        when jsonb_typeof(avatar_strokes) <> 'array' then false
        else jsonb_array_length(avatar_strokes) between 1 and 200
          and jsonb_array_length(
            jsonb_path_query_array(avatar_strokes, '$[*].points[*]')
          ) between 2 and 4000
      end
    );

comment on column public.profiles.avatar_kind is
  'none (avatar_color with the initial), preset or drawn. Set with set_avatar().';
comment on column public.profiles.avatar_preset is
  'Id of a design in the app, see avatar_preset_ids().';
comment on column public.profiles.avatar_strokes is
  'Strokes of a drawn avatar on a 1080 x 1080 canvas, without ids.';

-- ---------------------------------------------------------------------------
-- Validation (not callable through the API)
-- ---------------------------------------------------------------------------

-- The designs of the app. An id is never taken out while a profile may use it.
create or replace function public.avatar_preset_ids()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array[
    'face_smile', 'face_wink', 'face_laugh', 'face_cool',
    'face_sleepy', 'face_surprised', 'face_shy', 'face_tongue',
    'animal_cat', 'animal_bear', 'animal_bunny', 'animal_fox',
    'animal_panda', 'animal_frog', 'animal_chick', 'animal_penguin',
    'animal_owl', 'animal_fish',
    'shape_star', 'shape_heart', 'shape_flower', 'shape_sun',
    'shape_moon', 'shape_cloud'
  ];
$$;

-- True when p_stroke is a stroke of a drawn avatar and nothing else:
--   { "tool": "pen" | "marker" | "eraser",
--     "color": "#RRGGBB" (not for the eraser),
--     "width": 1..80, "points": [x1, y1, ...] }
-- Coordinates have at most one decimal and lie at most 40 units outside the
-- canvas, like those of a board. Unknown keys are refused, so that no text can
-- be stored here.
--
-- CASE guards keep each step from running on input it would fail on.
create or replace function public.avatar_stroke_valid(p_stroke jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p_stroke is null or jsonb_typeof(p_stroke) <> 'object' then false
    when p_stroke - array['tool', 'color', 'width', 'points'] <> '{}'::jsonb
      then false
    when jsonb_typeof(p_stroke -> 'tool') is distinct from 'string'
      or p_stroke ->> 'tool' not in ('pen', 'marker', 'eraser')
      then false
    when p_stroke ->> 'tool' = 'eraser' and p_stroke ? 'color' then false
    when p_stroke ->> 'tool' <> 'eraser'
      and (jsonb_typeof(p_stroke -> 'color') is distinct from 'string'
        or p_stroke ->> 'color' !~ '^#[0-9A-Fa-f]{6}$')
      then false
    when jsonb_typeof(p_stroke -> 'width') is distinct from 'number' then false
    when (p_stroke ->> 'width')::numeric not between 1 and 80
      or (p_stroke ->> 'width')::numeric
        <> round((p_stroke ->> 'width')::numeric, 1)
      then false
    when jsonb_typeof(p_stroke -> 'points') is distinct from 'array' then false
    when jsonb_array_length(p_stroke -> 'points') < 2
      or jsonb_array_length(p_stroke -> 'points') % 2 <> 0
      then false
    else (
      select bool_and(
        case
          when jsonb_typeof(e.value) <> 'number' then false
          else (e.value)::numeric between -40 and 1120
            and (e.value)::numeric = round((e.value)::numeric, 1)
        end
      )
      from jsonb_array_elements(p_stroke -> 'points') as e
    )
  end;
$$;

revoke execute on function public.avatar_preset_ids() from public, anon, authenticated;
revoke execute on function public.avatar_stroke_valid(jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- set_avatar
-- ---------------------------------------------------------------------------

-- Changes the caller's own avatar. p_preset is only read for 'preset' and
-- p_strokes only for 'drawn'; 'none' goes back to the coloured circle.
create or replace function public.set_avatar(
  p_kind text,
  p_preset text default null,
  p_strokes jsonb default null
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  c_max_strokes constant int := 200;
  c_max_values constant int := 4000;
  c_max_bytes constant int := 24576;
  v_user_id uuid := public.require_board_user();
  v_stroke jsonb;
  v_values int := 0;
begin
  if p_kind is null or p_kind not in ('none', 'preset', 'drawn') then
    raise exception 'invalid_avatar_kind' using errcode = 'P0001';
  end if;

  if p_kind = 'preset' and (
    p_preset is null or p_preset <> all (public.avatar_preset_ids())
  ) then
    raise exception 'invalid_avatar_preset' using errcode = 'P0001';
  end if;

  if p_kind = 'drawn' then
    if p_strokes is null
       or jsonb_typeof(p_strokes) <> 'array'
       or jsonb_array_length(p_strokes) = 0 then
      raise exception 'invalid_avatar_strokes' using errcode = 'P0001';
    end if;
    -- The sizes come first: they bound the work of the checks below.
    if octet_length(p_strokes::text) > c_max_bytes
       or jsonb_array_length(p_strokes) > c_max_strokes then
      raise exception 'avatar_too_large' using errcode = 'P0001';
    end if;
    for v_stroke in select e.value from jsonb_array_elements(p_strokes) as e
    loop
      if not public.avatar_stroke_valid(v_stroke) then
        raise exception 'invalid_avatar_strokes' using errcode = 'P0001';
      end if;
      v_values := v_values + jsonb_array_length(v_stroke -> 'points');
    end loop;
    if v_values > c_max_values then
      raise exception 'avatar_too_large' using errcode = 'P0001';
    end if;
  end if;

  update public.profiles p
  set avatar_kind = p_kind,
      avatar_preset = case when p_kind = 'preset' then p_preset end,
      avatar_strokes = case when p_kind = 'drawn' then p_strokes end
  where p.id = v_user_id;
end;
$$;

revoke execute on function public.set_avatar(text, text, jsonb) from public, anon;
grant execute on function public.set_avatar(text, text, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- Moderation
-- ---------------------------------------------------------------------------

-- Takes a user's avatar away; they are shown as the coloured circle again.
-- For moderators, not for the app.
create or replace function public.reset_avatar(p_user_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  update public.profiles p
  set avatar_kind = 'none', avatar_preset = null, avatar_strokes = null
  where p.id = p_user_id;
  if not found then
    raise exception 'user_not_found' using errcode = 'P0001';
  end if;
end;
$$;

revoke execute on function public.reset_avatar(uuid) from public, anon, authenticated;
grant execute on function public.reset_avatar(uuid) to service_role;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- As in *_create_boards.sql, plus the avatars. The columns of a function can
-- only change by creating it again.
drop function public.get_board_members(uuid);

create function public.get_board_members(p_board_id uuid)
returns table (
  user_id uuid,
  role text,
  joined_at timestamptz,
  username text,
  display_name text,
  avatar_color text,
  avatar_kind text,
  avatar_preset text,
  avatar_strokes jsonb
)
language plpgsql
stable
security definer
set search_path = ''
as $$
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
  select m.user_id, m.role, m.joined_at, p.username, p.display_name,
         p.avatar_color, p.avatar_kind, p.avatar_preset, p.avatar_strokes
  from public.board_members m
  join public.profiles p on p.id = m.user_id
  where m.board_id = p_board_id
  order by m.joined_at, m.user_id;
end;
$$;

revoke execute on function public.get_board_members(uuid) from public, anon;
grant execute on function public.get_board_members(uuid) to authenticated;

-- As in *_voice_after_finish.sql, plus the avatar. The voice-token function
-- reads display_name and avatar_color by name, so it works as it is.
drop function public.voice_access(uuid);

create function public.voice_access(p_board_id uuid)
returns table (
  display_name text,
  avatar_color text,
  avatar_kind text,
  avatar_preset text,
  avatar_strokes jsonb
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards%rowtype;
  v_recent integer;
begin
  select b.* into v_board
  from public.boards b
  where b.id = p_board_id;

  -- A board the user is not in reads as missing: no hint that it exists.
  if not found or not exists (
    select 1
    from public.board_members m
    where m.board_id = p_board_id
      and m.user_id = v_user_id
  ) then
    raise exception 'not_a_member' using errcode = 'P0001';
  end if;

  if not public.board_is_live(v_board.status, v_board.last_activity_at)
     and not coalesce(
       v_board.status = 'finished'
         and v_board.finished_at > now() - public.voice_after_finish(),
       false
     ) then
    raise exception 'board_closed' using errcode = 'P0001';
  end if;

  if v_board.visibility <> 'private' then
    raise exception 'voice_not_available' using errcode = 'P0001';
  end if;

  -- Rate limit: forget this user's requests older than a minute, then
  -- count the rest.
  delete from public.voice_token_requests r
  where r.user_id = v_user_id
    and r.requested_at < now() - interval '1 minute';

  select count(*) into v_recent
  from public.voice_token_requests r
  where r.user_id = v_user_id;

  if v_recent >= public.voice_token_limit() then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;

  insert into public.voice_token_requests (user_id) values (v_user_id);

  return query
  select p.display_name, p.avatar_color, p.avatar_kind, p.avatar_preset,
         p.avatar_strokes
  from public.profiles p
  where p.id = v_user_id;
end;
$$;

revoke execute on function public.voice_access(uuid) from public, anon;
grant execute on function public.voice_access(uuid) to authenticated;

-- As in *_community_reactions_reports.sql, plus the avatars of the credits.
-- Like the name, an avatar can tell who somebody is: a credit only has the
-- avatar fields when it shows the name.
create or replace function public.post_json(
  p_post public.posts,
  p_user_id uuid
)
returns jsonb
language sql
volatile
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p_post.id,
    'kind', p_post.kind,
    'status', p_post.status,
    'created_at', p_post.created_at,
    'reaction_count', p_post.reaction_count,
    'idea', (
      select jsonb_build_object(
        'mood', c.mood, 'text_ar', c.text_ar, 'text_en', c.text_en
      )
      from public.challenge_rounds r
      join public.challenge_candidates c on c.id = r.candidate_id
      where r.id = p_post.round_id and c.own_text is null
    ),
    'credits', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'name', case when c.shows_name then f.display_name end,
          'me', c.user_id is not distinct from p_user_id
        )
        || case when c.shows_name
          then jsonb_build_object(
            'avatar_color', f.avatar_color,
            'avatar_kind', f.avatar_kind,
            'avatar_preset', f.avatar_preset,
            'avatar_strokes', f.avatar_strokes
          )
          else '{}'::jsonb
        end
        -- The anonymous ones last and in random order, so that their place
        -- says nothing.
        order by
          c.shows_name desc,
          case when c.shows_name then f.display_name end,
          random()
      )
      from public.post_credits c
      join public.profiles f on f.id = c.user_id
      where c.post_id = p_post.id
    ), '[]'::jsonb),
    'name_shown', (
      select c.shows_name
      from public.post_credits c
      where c.post_id = p_post.id and c.user_id = p_user_id
    ),
    'reactions', public.post_reactions_json(p_post.id),
    'my_reactions', coalesce((
      select jsonb_agg(r.reaction order by r.reaction)
      from public.post_reactions r
      where r.post_id = p_post.id and r.user_id = p_user_id
    ), '[]'::jsonb)
  );
$$;

revoke execute on function public.post_json(public.posts, uuid) from public, anon, authenticated;

notify pgrst, 'reload schema';
