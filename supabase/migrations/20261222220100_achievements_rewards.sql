-- Achievements, cosmetic rewards and the profile showcase.
--
-- An achievement is unlocked by the server, for good, when what it counts
-- reaches its threshold. It counts events of the XP ledger (*_xp_ledger.sql),
-- or the level.
--
-- A reward is a frame around the avatar, a title next to the name, or a brush.
-- Rewards change how things look and nothing else. Each is unlocked by a level
-- or by an achievement. The app draws the frames and brushes; what it needs
-- from here is their ids. A user wears at most one frame and one title.
--
-- The showcase of a profile has the level, the frame, the title and up to
-- three achievements the user picked. Members of a board they share can see it
-- and nobody else. There is no ranking of users anywhere.
--
-- Clients have no access to the tables below. They read with my_progress() and
-- get_profile_showcase(), and write with equip_reward(), set_showcase() and
-- mark_progress_seen(), each about the caller only.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   invalid_reward_kind    not frame or title
--   reward_not_found       no such reward of this kind
--   reward_locked          the caller has not unlocked it
--   showcase_limit         more than 3 achievements
--   achievement_locked     the caller has not unlocked it, or there is none
--   showcase_not_visible   no board in common with this user, or no such user
--
-- and, as before: not_authenticated, profile_required.

-- ---------------------------------------------------------------------------
-- The catalogs
-- ---------------------------------------------------------------------------

create table public.rewards (
  id text primary key,
  kind text not null,
  name_ar text not null,
  name_en text not null,
  -- The level that unlocks it; null when an achievement does.
  unlock_level integer,
  -- The order in which the app lists them.
  position integer not null,

  constraint rewards_kind_check check (kind in ('frame', 'title', 'brush')),
  -- The id says the kind, so a stroke cannot name a title as its brush.
  constraint rewards_id_format
    check (id ~ '^[a-z_]{1,40}$' and starts_with(id, kind || '_')),
  constraint rewards_unlock_level_check check (unlock_level >= 1)
);

comment on table public.rewards is
  'Frames, titles and brushes. Internal: read through functions only.';

create table public.achievements (
  id text primary key,
  title_ar text not null,
  title_en text not null,
  description_ar text not null,
  description_en text not null,
  -- Name of a symbol in the app.
  icon text not null,
  -- What is counted: a kind of event in the XP ledger, or the level.
  criteria text not null,
  threshold integer not null,
  -- What it unlocks, if anything.
  reward_id text references public.rewards (id),
  position integer not null,

  constraint achievements_criteria_check check (
    criteria in (
      'board_finished', 'challenge_round', 'post_published',
      'reaction_received', 'photo_added', 'badge_received', 'level'
    )
  ),
  constraint achievements_threshold_check check (threshold >= 1),
  constraint achievements_reward_key unique (reward_id)
);

comment on table public.achievements is
  'What can be achieved. Internal: read through functions only.';

create table public.user_achievements (
  user_id uuid not null references public.profiles (id) on delete cascade,
  achievement_id text not null references public.achievements (id) on delete cascade,
  unlocked_at timestamptz not null default now(),
  -- When a device of the user told them about it.
  seen_at timestamptz,

  primary key (user_id, achievement_id)
);

comment on table public.user_achievements is
  'Who unlocked what. Internal: written by the server only.';

create index user_achievements_achievement_idx
  on public.user_achievements (achievement_id);

-- No policies: only security definer functions use these tables.
alter table public.rewards enable row level security;
alter table public.achievements enable row level security;
alter table public.user_achievements enable row level security;

revoke all on table public.rewards from public, anon, authenticated;
revoke all on table public.achievements from public, anon, authenticated;
revoke all on table public.user_achievements from public, anon, authenticated;

insert into public.rewards (position, id, kind, unlock_level, name_ar, name_en) values
  (1, 'frame_pencil', 'frame', 4, 'خط الرصاص', 'Pencil line'),
  (2, 'frame_dots', 'frame', 6, 'عقد النقاط', 'String of dots'),
  (3, 'frame_petals', 'frame', null, 'بتلات', 'Petals'),
  (4, 'frame_sun', 'frame', 10, 'أشعة الشمس', 'Sunrays'),
  (5, 'frame_zigzag', 'frame', null, 'مسنّن', 'Zigzag'),
  (6, 'frame_scallop', 'frame', null, 'دانتيل', 'Lace'),
  (7, 'frame_confetti', 'frame', null, 'قصاصات ملوّنة', 'Confetti'),
  (8, 'frame_aurora', 'frame', 20, 'شفق', 'Aurora'),
  (11, 'title_company', 'title', null, 'رفقة اللوحة', 'Good company'),
  (12, 'title_margins', 'title', 3, 'ريشة الهوامش', 'Quill of the margins'),
  (13, 'title_star', 'title', null, 'نجمة الجولة', 'Star of the round'),
  (14, 'title_colours', 'title', 7, 'نبض الألوان', 'Pulse of colour'),
  (15, 'title_gallery', 'title', null, 'ركن المعرض', 'Gallery corner'),
  (16, 'title_memories', 'title', null, 'صندوق الذكريات', 'Box of memories'),
  (17, 'title_team', 'title', null, 'روح الفريق', 'Team spirit'),
  (18, 'title_ink', 'title', 15, 'همسة حبر', 'Whisper of ink'),
  (21, 'brush_dashes', 'brush', 2, 'متقطّع', 'Dashes'),
  (22, 'brush_beads', 'brush', 5, 'خرز', 'Beads'),
  (23, 'brush_ribbon', 'brush', null, 'شريط', 'Ribbon'),
  (24, 'brush_twin', 'brush', 8, 'خط مزدوج', 'Twin line'),
  (25, 'brush_stars', 'brush', 12, 'نجوم', 'Stars');

insert into public.achievements (
  position, id, icon, criteria, threshold, reward_id,
  title_ar, title_en, description_ar, description_en
) values
  (1, 'boards_1', 'board', 'board_finished', 1, 'title_company',
   'أول لوحة معاً', 'First board together',
   'أنهِ لوحة مع شخص آخر', 'Finish a board with someone else'),
  (2, 'boards_10', 'board', 'board_finished', 10, 'frame_petals',
   'عشر لوحات معاً', 'Ten boards together',
   'أنهِ 10 لوحات مع آخرين', 'Finish 10 boards with others'),
  (3, 'boards_30', 'board', 'board_finished', 30, 'title_team',
   'مرسم الأصدقاء', 'A studio of friends',
   'أنهِ 30 لوحة مع آخرين', 'Finish 30 boards with others'),
  (4, 'rounds_1', 'challenge', 'challenge_round', 1, null,
   'التحدي الأول', 'First challenge',
   'ارسم في جولة تحدٍّ', 'Draw in a challenge round'),
  (5, 'rounds_10', 'challenge', 'challenge_round', 10, 'brush_ribbon',
   'عشر جولات', 'Ten rounds',
   'ارسم في 10 جولات تحدٍّ', 'Draw in 10 challenge rounds'),
  (6, 'rounds_30', 'challenge', 'challenge_round', 30, 'frame_zigzag',
   'فكرة وراء فكرة', 'Idea after idea',
   'ارسم في 30 جولة تحدٍّ', 'Draw in 30 challenge rounds'),
  (7, 'badges_1', 'badge', 'badge_received', 1, 'title_star',
   'أول وسام', 'First badge',
   'احصل على وسام لرسمتك في جولة مواجهة', 'Get a badge for your drawing in a versus round'),
  (8, 'badges_15', 'badge', 'badge_received', 15, 'frame_scallop',
   'رفّ الأوسمة', 'A shelf of badges',
   'احصل على 15 وسامًا في جولات المواجهة', 'Get 15 badges in versus rounds'),
  (9, 'posts_1', 'community', 'post_published', 1, null,
   'إلى المجتمع', 'Out in the open',
   'انشر رسمة في المجتمع', 'Publish a drawing in the community'),
  (10, 'posts_5', 'community', 'post_published', 5, 'title_gallery',
   'معرض صغير', 'A small gallery',
   'انشر 5 رسمات في المجتمع', 'Publish 5 drawings in the community'),
  (11, 'reactions_10', 'reaction', 'reaction_received', 10, null,
   'رسمة محبوبة', 'Well liked',
   'احصل على 10 تفاعلات على منشوراتك', 'Get 10 reactions on your posts'),
  (12, 'reactions_100', 'reaction', 'reaction_received', 100, 'frame_confetti',
   'مئة تفاعل', 'A hundred reactions',
   'احصل على 100 تفاعل على منشوراتك', 'Get 100 reactions on your posts'),
  (13, 'photos_5', 'photo', 'photo_added', 5, null,
   'أول الألبوم', 'The first pages',
   'أضف 5 صور إلى لوحات الذكريات', 'Add 5 photos to scrapbooks'),
  (14, 'photos_25', 'photo', 'photo_added', 25, 'title_memories',
   'ألبوم ممتلئ', 'A full album',
   'أضف 25 صورة إلى لوحات الذكريات', 'Add 25 photos to scrapbooks'),
  (15, 'level_5', 'level', 'level', 5, null,
   'المستوى الخامس', 'Level five',
   'صِل إلى المستوى 5', 'Reach level 5'),
  (16, 'level_10', 'level', 'level', 10, null,
   'المستوى العاشر', 'Level ten',
   'صِل إلى المستوى 10', 'Reach level 10');

-- ---------------------------------------------------------------------------
-- What a user wears and shows
-- ---------------------------------------------------------------------------

-- Not writable for users: their update privilege names other columns only.
alter table public.profiles
  add column equipped_frame text references public.rewards (id) on delete set null,
  add column equipped_title text references public.rewards (id) on delete set null,
  -- Ids of achievements, in the order the user picked.
  add column showcase text[] not null default '{}',
  -- The highest level the user was told about; the level itself is computed.
  add column level_seen integer not null default 1,
  add constraint profiles_showcase_limit check (cardinality(showcase) <= 3);

comment on column public.profiles.equipped_frame is
  'Frame around the avatar. Set with equip_reward().';
comment on column public.profiles.equipped_title is
  'Title next to the name. Set with equip_reward().';
comment on column public.profiles.showcase is
  'Achievements on the profile. Set with set_showcase().';

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

create or replace function public.user_xp(p_user_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum(e.amount), 0)::integer
  from public.xp_events e
  where e.user_id = p_user_id;
$$;

-- What achievements count, by criteria. One that is missing is 0.
create or replace function public.achievement_counts(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_object_agg(by_kind.kind, by_kind.n), '{}'::jsonb)
    || jsonb_build_object(
      'level', public.level_for_xp(public.user_xp(p_user_id))
    )
  from (
    select e.kind, count(*) as n
    from public.xp_events e
    where e.user_id = p_user_id
    group by e.kind
  ) as by_kind;
$$;

-- Unlocks what the user has reached. What is unlocked stays.
create or replace function public.grant_achievements(p_user_id uuid)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  insert into public.user_achievements (user_id, achievement_id)
  select p_user_id, a.id
  from public.achievement_counts(p_user_id) as counts
  join public.achievements a
    on coalesce((counts ->> a.criteria)::integer, 0) >= a.threshold
  on conflict on constraint user_achievements_pkey do nothing;
$$;

-- True when the user may use this reward.
create or replace function public.reward_unlocked(
  p_user_id uuid,
  p_kind text,
  p_reward_id text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.rewards r
    where r.id = p_reward_id
      and r.kind = p_kind
      and (
        r.unlock_level <= public.level_for_xp(public.user_xp(p_user_id))
        or exists (
          select 1
          from public.achievements a
          join public.user_achievements u on u.achievement_id = a.id
          where a.reward_id = r.id and u.user_id = p_user_id
        )
      )
  );
$$;

-- The level of a user and how far the next one is.
create or replace function public.level_json(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'xp', now_at.xp,
    'level', now_at.level,
    'level_xp', public.xp_for_level(now_at.level),
    'next_level_xp', public.xp_for_level(now_at.level + 1)
  )
  from (
    select total.xp, public.level_for_xp(total.xp) as level
    from (select public.user_xp(p_user_id) as xp) as total
  ) as now_at;
$$;

revoke execute on function public.user_xp(uuid) from public, anon, authenticated;
revoke execute on function public.achievement_counts(uuid) from public, anon, authenticated;
revoke execute on function public.grant_achievements(uuid) from public, anon, authenticated;
revoke execute on function public.reward_unlocked(uuid, text, text) from public, anon, authenticated;
revoke execute on function public.level_json(uuid) from public, anon, authenticated;

-- Every event may unlock something, also one beyond the daily cap.
create or replace function public.handle_xp_event_added()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.grant_achievements(new.user_id);
  return null;
end;
$$;

revoke execute on function public.handle_xp_event_added() from public, anon, authenticated;

create trigger xp_events_achievements_after_insert
  after insert on public.xp_events
  for each row
  execute function public.handle_xp_event_added();

-- What users reached before this migration. They are told when they open the
-- app, like about any other.
select public.grant_achievements(active.user_id)
from (select distinct e.user_id from public.xp_events e) as active;

-- ---------------------------------------------------------------------------
-- my_progress
-- ---------------------------------------------------------------------------

-- Everything about the caller:
--
--   xp, level         the total and the level it gives
--   level_xp,         the totals at which this level started and the next one
--   next_level_xp     starts
--   frame, title      what they wear; null for nothing
--   showcase          the achievements they picked
--   new_level         the level, when they were not told about it yet
--   achievements      all of them: unlocked_at is null and progress counts
--                     towards the threshold while they are locked; new says
--                     that they were not told about it yet
--   rewards           all of them, with what unlocks each
create or replace function public.my_progress()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_counts jsonb := public.achievement_counts(v_user_id);
  v_level integer := (v_counts ->> 'level')::integer;
begin
  return public.level_json(v_user_id)
    || (
      select jsonb_build_object(
        'frame', p.equipped_frame,
        'title', p.equipped_title,
        'showcase', to_jsonb(p.showcase),
        'new_level', case when v_level > p.level_seen then v_level end
      )
      from public.profiles p
      where p.id = v_user_id
    )
    || jsonb_build_object(
      'achievements', (
        select jsonb_agg(
          jsonb_build_object(
            'id', a.id,
            'title_ar', a.title_ar,
            'title_en', a.title_en,
            'description_ar', a.description_ar,
            'description_en', a.description_en,
            'icon', a.icon,
            'threshold', a.threshold,
            'progress', least(
              coalesce((v_counts ->> a.criteria)::integer, 0), a.threshold
            ),
            'reward_id', a.reward_id,
            'unlocked_at', u.unlocked_at,
            'new', u.unlocked_at is not null and u.seen_at is null
          )
          order by a.position
        )
        from public.achievements a
        left join public.user_achievements u
          on u.achievement_id = a.id and u.user_id = v_user_id
      ),
      'rewards', (
        select jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'kind', r.kind,
            'name_ar', r.name_ar,
            'name_en', r.name_en,
            'unlock_level', r.unlock_level,
            'achievement_id', a.id,
            'unlocked', public.reward_unlocked(v_user_id, r.kind, r.id)
          )
          order by r.position
        )
        from public.rewards r
        left join public.achievements a on a.reward_id = r.id
      )
    );
end;
$$;

revoke execute on function public.my_progress() from public, anon;
grant execute on function public.my_progress() to authenticated;

-- Remembers that a device told the caller about a level and achievements, so
-- that no other one does.
create or replace function public.mark_progress_seen(
  p_level integer default null,
  p_achievements text[] default '{}'
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_level integer := public.level_for_xp(public.user_xp(v_user_id));
begin
  update public.profiles p
  -- Never a level that is still to come.
  set level_seen = least(p_level, v_level)
  where p.id = v_user_id
    and p_level is not null
    and p.level_seen < least(p_level, v_level);

  update public.user_achievements u
  set seen_at = now()
  where u.user_id = v_user_id
    and u.achievement_id = any (p_achievements)
    and u.seen_at is null;
end;
$$;

revoke execute on function public.mark_progress_seen(integer, text[]) from public, anon;
grant execute on function public.mark_progress_seen(integer, text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- Choosing
-- ---------------------------------------------------------------------------

-- Puts a frame or a title on the caller, in place of the one they had. Null
-- takes it off.
create or replace function public.equip_reward(
  p_kind text,
  p_reward_id text default null
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_kind is null or p_kind not in ('frame', 'title') then
    raise exception 'invalid_reward_kind' using errcode = 'P0001';
  end if;
  if p_reward_id is not null then
    if not exists (
      select 1 from public.rewards r
      where r.id = p_reward_id and r.kind = p_kind
    ) then
      raise exception 'reward_not_found' using errcode = 'P0001';
    end if;
    if not public.reward_unlocked(v_user_id, p_kind, p_reward_id) then
      raise exception 'reward_locked' using errcode = 'P0001';
    end if;
  end if;

  update public.profiles p
  set equipped_frame = case when p_kind = 'frame' then p_reward_id else p.equipped_frame end,
      equipped_title = case when p_kind = 'title' then p_reward_id else p.equipped_title end
  where p.id = v_user_id;
end;
$$;

revoke execute on function public.equip_reward(text, text) from public, anon;
grant execute on function public.equip_reward(text, text) to authenticated;

-- Picks the achievements on the caller's profile, at most 3, in this order.
create or replace function public.set_showcase(p_achievements text[])
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  -- Each once, where it came first.
  v_picked text[] := array(
    select picked.id
    from unnest(p_achievements) with ordinality as picked (id, place)
    group by picked.id
    order by min(picked.place)
  );
begin
  if cardinality(v_picked) > 3 then
    raise exception 'showcase_limit' using errcode = 'P0001';
  end if;
  if exists (
    select 1
    from unnest(v_picked) as picked (id)
    where not exists (
      select 1 from public.user_achievements u
      where u.user_id = v_user_id and u.achievement_id = picked.id
    )
  ) then
    raise exception 'achievement_locked' using errcode = 'P0001';
  end if;

  update public.profiles p set showcase = v_picked where p.id = v_user_id;
end;
$$;

revoke execute on function public.set_showcase(text[]) from public, anon;
grant execute on function public.set_showcase(text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- get_profile_showcase
-- ---------------------------------------------------------------------------

-- The showcase of the caller, or of someone they share a board with. The same
-- error for a user they do not and for one that does not exist.
create or replace function public.get_profile_showcase(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_user_id is distinct from v_user_id and not exists (
    select 1
    from public.board_members mine
    join public.board_members theirs on theirs.board_id = mine.board_id
    where mine.user_id = v_user_id and theirs.user_id = p_user_id
  ) then
    raise exception 'showcase_not_visible' using errcode = 'P0001';
  end if;

  return public.level_json(p_user_id) || (
    select jsonb_build_object(
      'frame', p.equipped_frame,
      'title', p.equipped_title,
      'achievements', coalesce((
        select jsonb_agg(
          jsonb_build_object(
            'id', a.id,
            'title_ar', a.title_ar,
            'title_en', a.title_en,
            'description_ar', a.description_ar,
            'description_en', a.description_en,
            'icon', a.icon
          )
          order by picked.place
        )
        from unnest(p.showcase) with ordinality as picked (id, place)
        join public.achievements a on a.id = picked.id
      ), '[]'::jsonb)
    )
    from public.profiles p
    where p.id = p_user_id
  );
end;
$$;

revoke execute on function public.get_profile_showcase(uuid) from public, anon;
grant execute on function public.get_profile_showcase(uuid) to authenticated;

notify pgrst, 'reload schema';
