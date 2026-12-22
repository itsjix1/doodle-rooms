-- The weekly event of the community: one theme a week, the same for everyone.
--
-- A week starts on Monday at 00:00 UTC, and is named by the date of that
-- Monday. Its theme follows from the date: the themes of public.event_themes
-- take turns in the order of their position and start over, so nobody has to do
-- anything. To add or change themes, write SQL:
--
--   insert into public.event_themes (position, text_ar, text_en)
--   values (27, '...', '...');
--
-- Another number of themes moves which one comes when. A week that has a post
-- keeps the text it was held with (public.weekly_events).
--
-- Whoever publishes a work can add it to the event of the current week, and
-- only while publishing it. It is a post like any other: it counts for the
-- limit of posts, is in the community, and can be reported, hidden, removed
-- and withdrawn. There are no winners and no order but the newest first.
--
-- The first post of a user in the event of a week gives them 30 XP
-- (event_joined).
--
-- Guests can read the current event and its posts, as they can the community.
-- Past events are for signed-in users.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   event_over          not the event of the current week
--   event_not_found     no such event
--
-- and those of publish_work().

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.event_themes (
  position integer primary key,
  text_ar text not null,
  text_en text not null,

  constraint event_themes_position_positive check (position >= 1),
  constraint event_themes_text_ar_check
    check (text_ar = btrim(text_ar) and char_length(text_ar) between 1 and 60),
  constraint event_themes_text_en_check
    check (text_en = btrim(text_en) and char_length(text_en) between 1 and 60),
  constraint event_themes_text_ar_key unique (text_ar),
  constraint event_themes_text_en_key unique (text_en)
);

comment on table public.event_themes is
  'Themes of the weekly event. Internal: changed with SQL, read through functions only.';

-- The weeks somebody took part in.
create table public.weekly_events (
  week date primary key,
  text_ar text not null,
  text_en text not null,

  constraint weekly_events_week_is_monday check (extract(isodow from week) = 1)
);

comment on table public.weekly_events is
  'Weekly events that have posts. Internal: written by publish_work() only.';

alter table public.posts
  add column event_week date references public.weekly_events (week);

comment on column public.posts.event_week is
  'The weekly event the post is part of, if any.';

create index posts_event_idx
  on public.posts (event_week, created_at desc, id desc)
  where event_week is not null and status = 'published';

-- No policies: only security definer functions use these tables.
alter table public.event_themes enable row level security;
alter table public.weekly_events enable row level security;

revoke all on table public.event_themes from public, anon, authenticated;
revoke all on table public.weekly_events from public, anon, authenticated;

insert into public.event_themes (position, text_ar, text_en) values
  (1, 'نافذة على مكان آخر', 'A window to somewhere else'),
  (2, 'حيوانات لها مهن', 'Animals with jobs'),
  (3, 'أصغر بيت في العالم', 'The smallest house in the world'),
  (4, 'ما يعيش تحت الأمواج', 'What lives under the waves'),
  (5, 'آلة تفعل شيئاً واحداً مضحكاً', 'A machine that does one silly thing'),
  (6, 'حديقة في الليل', 'A garden at night'),
  (7, 'فطورك المفضل', 'Your favourite breakfast'),
  (8, 'خريطة جزيرة خيالية', 'Map of an imaginary island'),
  (9, 'الأزرق ودرجاته فقط', 'Only shades of blue'),
  (10, 'أشياء وجدتها في جيبي', 'Things I found in my pocket'),
  (11, 'شجرة مليئة بالأبواب', 'A tree full of doors'),
  (12, 'لو كانت الريح تُرى', 'If you could see the wind'),
  (13, 'حذاء له حكاية', 'A shoe with a story'),
  (14, 'مدينة فوق الغيوم', 'A city above the clouds'),
  (15, 'لو تكلمت الأشياء', 'If things could talk'),
  (16, 'مطر داخل البيت', 'Rain inside the house'),
  (17, 'رحلة طائرة من ورق', 'The journey of a paper plane'),
  (18, 'وجوه من فواكه وخضار', 'Faces made of fruit and vegetables'),
  (19, 'مكتبة الكتب الغريبة', 'The library of strange books'),
  (20, 'عملاق وصديقه الصغير', 'A giant and their tiny friend'),
  (21, 'كوكب لم يزره أحد', 'A planet nobody has visited'),
  (22, 'شكل الموسيقى', 'The shape of music'),
  (23, 'أطول جسر', 'The longest bridge'),
  (24, 'ما يراه القمر', 'What the moon sees'),
  (25, 'كنز في العلّية', 'Treasure in the attic'),
  (26, 'هدية لصديق', 'A gift for a friend');

-- ---------------------------------------------------------------------------
-- Which event it is (internal, not callable through the API)
-- ---------------------------------------------------------------------------

-- The Monday (UTC) of the week p_at is in.
create or replace function public.event_week_of(p_at timestamptz)
returns date
language sql
immutable
set search_path = ''
as $$
  select date_trunc('week', p_at at time zone 'UTC')::date;
$$;

-- The event of a week. Null when there are no themes.
create or replace function public.event_of_week(p_week date)
returns public.weekly_events
language sql
stable
security definer
set search_path = ''
as $$
  select row(found.week, found.text_ar, found.text_en)::public.weekly_events
  from (
    select w.week, w.text_ar, w.text_en, 1 as pick
    from public.weekly_events w
    where w.week = p_week
    union all
    select p_week, t.text_ar, t.text_en, 2
    from (
      select h.*,
             row_number() over (order by h.position) - 1 as place,
             count(*) over () as total
      from public.event_themes h
    ) as t
    -- The first theme had the week of 21 December 2026. The remainder of an
    -- earlier week is negative.
    where t.place = mod(
      mod((p_week - date '2026-12-21') / 7, t.total) + t.total, t.total
    )
  ) as found
  order by found.pick
  limit 1;
$$;

create or replace function public.event_json(p_event public.weekly_events)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select case when p_event.week is not null then jsonb_build_object(
    'week', p_event.week,
    'text_ar', p_event.text_ar,
    'text_en', p_event.text_en,
    'starts_at', p_event.week::timestamp at time zone 'UTC',
    'ends_at', (p_event.week + 7)::timestamp at time zone 'UTC'
  ) end;
$$;

revoke execute on function public.event_week_of(timestamptz) from public, anon, authenticated;
revoke execute on function public.event_of_week(date) from public, anon, authenticated;
revoke execute on function public.event_json(public.weekly_events) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- XP, achievements and rewards
-- ---------------------------------------------------------------------------

alter table public.xp_events
  drop constraint xp_events_kind_check,
  add constraint xp_events_kind_check check (
    kind in (
      'board_finished', 'challenge_round', 'post_published',
      'reaction_received', 'photo_added', 'badge_received', 'event_joined'
    )
  );

-- As in *_xp_ledger.sql, plus event_joined: the source of the event is the
-- week, so it is granted once a week.
create or replace function public.xp_rules()
returns table (kind text, amount integer, daily_cap integer)
language sql
immutable
set search_path = ''
as $$
  values
    ('board_finished', 40, 120),
    ('challenge_round', 15, 90),
    ('post_published', 20, 60),
    ('reaction_received', 3, 30),
    ('photo_added', 0, 0),
    ('badge_received', 0, 0),
    ('event_joined', 30, 30);
$$;

create or replace function public.handle_post_published_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.grant_xp(new.publisher_id, 'post_published', new.id::text);
  if new.event_week is not null then
    perform public.grant_xp(new.publisher_id, 'event_joined', new.event_week::text);
  end if;
  return null;
end;
$$;

revoke execute on function public.xp_rules() from public, anon, authenticated;
revoke execute on function public.handle_post_published_xp() from public, anon, authenticated;

alter table public.achievements
  drop constraint achievements_criteria_check,
  add constraint achievements_criteria_check check (
    criteria in (
      'board_finished', 'challenge_round', 'post_published',
      'reaction_received', 'photo_added', 'badge_received', 'event_joined',
      'level'
    )
  );

insert into public.rewards (position, id, kind, unlock_level, name_ar, name_en) values
  (9, 'frame_bunting', 'frame', null, 'أعلام الزينة', 'Bunting'),
  (19, 'title_weeks', 'title', null, 'ضيف الأسابيع', 'Guest of the weeks');

insert into public.achievements (
  position, id, icon, criteria, threshold, reward_id,
  title_ar, title_en, description_ar, description_en
) values
  (17, 'events_1', 'event', 'event_joined', 1, null,
   'أول فعالية', 'First event',
   'أضف رسمة إلى فعالية الأسبوع', 'Add a drawing to a weekly event'),
  (18, 'events_5', 'event', 'event_joined', 5, 'title_weeks',
   'خمس فعاليات', 'Five events',
   'شارك في 5 فعاليات أسبوعية', 'Take part in 5 weekly events'),
  (19, 'events_15', 'event', 'event_joined', 15, 'frame_bunting',
   'صديق الفعاليات', 'Friend of the events',
   'شارك في 15 فعالية أسبوعية', 'Take part in 15 weekly events');

-- ---------------------------------------------------------------------------
-- Publishing
-- ---------------------------------------------------------------------------

-- As in *_community_posts.sql, plus the event the post is added to. App
-- versions up to 1.3.1 do not name one. Without p_event_week nothing changes.
drop function public.publish_work(uuid, uuid, uuid, boolean);

create function public.publish_work(
  p_board_id uuid,
  p_round_id uuid default null,
  p_drawing_id uuid default null,
  p_show_name boolean default false,
  p_event_week date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_board public.boards;
  v_round public.challenge_rounds;
  v_author_id uuid;
  v_kind text;
  v_status text;
  v_published integer;
  v_oldest timestamptz;
  v_post_id uuid;
begin
  -- One publication at a time per user, so parallel requests cannot all pass
  -- the limit below.
  perform 1 from public.profiles p where p.id = v_user_id for no key update;
  perform public.assert_not_publish_banned(v_user_id);

  -- The members cannot change while they are credited. Raises not_a_member
  -- for a board that does not exist, too.
  perform public.lock_board_for_member(p_board_id, v_user_id);
  select b.* into v_board from public.boards b where b.id = p_board_id;

  if v_board.type = 'scrapbook' then
    raise exception 'scrapbook_not_publishable' using errcode = 'P0001';
  elsif v_board.type = 'challenge' then
    select r.* into v_round
    from public.challenge_rounds r
    where r.id = p_round_id and r.board_id = p_board_id;
    if not found or (v_round.mode = 'versus') <> (p_drawing_id is not null) then
      raise exception 'work_not_found' using errcode = 'P0001';
    end if;
    v_kind := v_round.mode;

    if v_kind = 'versus' then
      select d.author_id into v_author_id
      from public.challenge_drawings d
      where d.id = p_drawing_id and d.round_id = p_round_id;
      if not found then
        raise exception 'work_not_found' using errcode = 'P0001';
      end if;
      if v_author_id is distinct from v_user_id then
        raise exception 'not_your_drawing' using errcode = 'P0001';
      end if;
    end if;

    -- The last strokes may still arrive for a moment after the reveal.
    if v_round.started_at is null
       or v_round.phase not in ('reveal', 'done')
       or (
         public.board_is_live(v_board.status, v_board.last_activity_at)
         and now() <= v_round.ends_at + public.challenge_save_grace()
       ) then
      raise exception 'work_not_finished' using errcode = 'P0001';
    end if;
  else
    if p_round_id is not null or p_drawing_id is not null then
      raise exception 'work_not_found' using errcode = 'P0001';
    end if;
    if v_board.status <> 'finished' then
      raise exception 'work_not_finished' using errcode = 'P0001';
    end if;
    v_kind := 'board';
  end if;

  select p.status into v_status
  from public.posts p
  where coalesce(p.drawing_id, p.round_id, p.board_id)
    = coalesce(p_drawing_id, p_round_id, p_board_id);
  if v_status = 'withdrawn' then
    raise exception 'work_withdrawn' using errcode = 'P0001';
  elsif v_status is not null then
    raise exception 'already_published' using errcode = 'P0001';
  end if;

  if not exists (
    select 1
    from public.board_strokes s
    where s.board_id = p_board_id
      and s.round_id is not distinct from p_round_id
      and s.drawing_id is not distinct from p_drawing_id
      and s.tool <> 'eraser'
  ) then
    raise exception 'empty_work' using errcode = 'P0001';
  end if;

  -- Posts that were withdrawn since count too.
  select count(*), min(p.created_at) into v_published, v_oldest
  from public.posts p
  where p.publisher_id = v_user_id
    and p.created_at > now() - public.publish_window();
  if v_published >= public.publish_limit() then
    raise exception 'publish_limit' using
      errcode = 'P0001',
      detail = greatest(
        1,
        ceil(extract(epoch from v_oldest + public.publish_window() - now()))
      )::integer::text;
  end if;

  if p_event_week is not null then
    if p_event_week <> public.event_week_of(now()) then
      raise exception 'event_over' using errcode = 'P0001';
    end if;
    -- From its first post on, the week keeps its theme.
    insert into public.weekly_events (week, text_ar, text_en)
    select e.week, e.text_ar, e.text_en
    from public.event_of_week(p_event_week) as e
    where e.week is not null
    on conflict (week) do nothing;
    if not exists (
      select 1 from public.weekly_events w where w.week = p_event_week
    ) then
      raise exception 'event_not_found' using errcode = 'P0001';
    end if;
  end if;

  insert into public.posts (
    kind, board_id, round_id, drawing_id, publisher_id, event_week
  )
  values (
    v_kind, p_board_id, p_round_id, p_drawing_id, v_user_id, p_event_week
  )
  returning id into v_post_id;

  insert into public.post_credits (post_id, user_id, shows_name)
  select v_post_id, part.user_id,
         part.user_id = v_user_id and coalesce(p_show_name, false)
  from (
    -- A versus drawing belongs to its author alone.
    select m.user_id
    from public.board_members m
    where m.board_id = p_board_id and v_kind <> 'versus'
    union
    select s.author_id
    from public.board_strokes s
    where s.board_id = p_board_id
      and s.round_id is not distinct from p_round_id
      and s.drawing_id is not distinct from p_drawing_id
      and s.author_id is not null
  ) as part;

  insert into public.post_notices (post_id, user_id)
  select c.post_id, c.user_id
  from public.post_credits c
  where c.post_id = v_post_id and c.user_id <> v_user_id;

  return v_post_id;
end;
$$;

revoke execute on function public.publish_work(uuid, uuid, uuid, boolean, date) from public, anon;
grant execute on function public.publish_work(uuid, uuid, uuid, boolean, date) to authenticated;

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- The event of the current week. "event" is null when there are no themes.
create or replace function public.get_weekly_event()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'server_now', now(),
    'event', public.event_json(
      public.event_of_week(public.event_week_of(now()))
    )
  );
$$;

-- A page of the posts of an event, newest first, like get_community_feed()
-- with p_avatars. Guests can only read the current event.
create or replace function public.get_event_posts(
  p_week date,
  p_limit integer default 10,
  p_before_created_at timestamptz default null,
  p_before_id uuid default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_posts jsonb;
  v_ids uuid[];
begin
  if v_user_id is null
     and p_week is distinct from public.event_week_of(now()) then
    raise exception 'event_over' using errcode = 'P0001';
  end if;

  select
    jsonb_agg(
      public.post_json(page.post, v_user_id)
      order by (page.post).created_at desc, (page.post).id desc
    ),
    array_agg((page.post).id)
  into v_posts, v_ids
  from (
    select p as post
    from public.posts p
    where p.event_week = p_week
      and p.status = 'published'
      and (
        p_before_created_at is null
        or (p.created_at, p.id) < (p_before_created_at, p_before_id)
      )
      and not exists (
        select 1 from public.post_hidden_by_user h
        where h.user_id = v_user_id and h.post_id = p.id
      )
    order by p.created_at desc, p.id desc
    limit least(greatest(coalesce(p_limit, 10), 1), 30)
  ) as page;

  return jsonb_build_object(
    'posts', coalesce(v_posts, '[]'::jsonb),
    'avatars', public.post_avatars_json(v_ids)
  );
end;
$$;

-- The events before the current one that still have a post in the community,
-- newest first. Pass the last week of a page as p_before for the next one.
create or replace function public.get_past_events(
  p_limit integer default 20,
  p_before date default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.require_board_user();
  return coalesce((
    select jsonb_agg(public.event_json(page.event) order by (page.event).week desc)
    from (
      select w as event
      from public.weekly_events w
      where w.week < least(
          public.event_week_of(now()), coalesce(p_before, 'infinity'::date)
        )
        and exists (
          select 1 from public.posts p
          where p.event_week = w.week and p.status = 'published'
        )
      order by w.week desc
      limit least(greatest(coalesce(p_limit, 20), 1), 50)
    ) as page
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.get_weekly_event() from public;
revoke execute on function public.get_event_posts(date, integer, timestamptz, uuid) from public;
revoke execute on function public.get_past_events(integer, date) from public, anon;
grant execute on function public.get_weekly_event() to anon, authenticated;
grant execute on function public.get_event_posts(date, integer, timestamptz, uuid) to anon, authenticated;
grant execute on function public.get_past_events(integer, date) to authenticated;

notify pgrst, 'reload schema';
