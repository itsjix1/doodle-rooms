-- Experience points (XP): an append-only ledger of what users did together.
--
-- XP is granted by the triggers below only, when one of these happens:
--
--   board_finished      a board was finished, for each of its members, when
--                       there are at least two. A board finished alone gives
--                       nothing, and neither does one that expires.
--   challenge_round     the first ink a member saves in a round of a challenge
--   post_published      a work was published, for the one who published it
--   reaction_received   someone reacted to a post, for everyone credited on
--                       it. A reaction by one of its own artists gives nobody
--                       anything. Taking a reaction back takes no XP away, and
--                       giving it again gives none.
--
-- Two more kinds give no XP. They are only counted for achievements (see
-- *_achievements_rewards.sql):
--
--   photo_added         a photo on a scrapbook
--   badge_received      a badge for a drawing of a versus round
--
-- Nothing is granted for time spent in the app, or for coming back every day.
--
-- One event counts once: (user_id, kind, source_key) is unique, and the key
-- comes from the event itself. An event beyond the daily cap of its kind is
-- kept with an amount of 0, so that it cannot be granted on another day either,
-- and still counts for achievements.
--
-- The ledger has no reference to what an event was about, so it stays when a
-- board or a post is deleted. It goes away with the account. A reaction is
-- named by a hash: the ledger does not say who gave it.
--
-- The level is computed from the total with level_for_xp() and never stored.
--
-- Clients have no access to any of this. They read their progress with
-- my_progress().

-- ---------------------------------------------------------------------------
-- What to tune
-- ---------------------------------------------------------------------------

-- XP per event, and the most XP of that kind within a day (UTC).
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
    ('badge_received', 0, 0);
$$;

-- The total XP at which a level starts. Everyone starts at level 1; the next
-- ones need 50, 141, 260, 400, 559, ... in total.
create or replace function public.xp_for_level(p_level integer)
returns integer
language sql
immutable
set search_path = ''
as $$
  select round(50 * power(greatest(p_level, 1) - 1, 1.5))::integer;
$$;

-- The level of someone with this much XP.
create or replace function public.level_for_xp(p_xp integer)
returns integer
language sql
immutable
set search_path = ''
as $$
  -- The inverse of xp_for_level(), which rounds: it can be one level off.
  select case
    when public.xp_for_level(guess.level + 1) <= p_xp then guess.level + 1
    when public.xp_for_level(guess.level) > p_xp then greatest(guess.level - 1, 1)
    else guess.level
  end
  from (
    select floor(power(greatest(p_xp, 0) / 50.0, 2.0 / 3))::integer + 1 as level
  ) as guess;
$$;

revoke execute on function public.xp_rules() from public, anon, authenticated;
revoke execute on function public.xp_for_level(integer) from public, anon, authenticated;
revoke execute on function public.level_for_xp(integer) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The ledger
-- ---------------------------------------------------------------------------

create table public.xp_events (
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null,
  -- What happened, within the kind.
  source_key text not null,
  -- 0 beyond the daily cap, and for kinds that are only counted.
  amount integer not null,
  created_at timestamptz not null default now(),

  constraint xp_events_once_key unique (user_id, kind, source_key),
  constraint xp_events_kind_check check (
    kind in (
      'board_finished', 'challenge_round', 'post_published',
      'reaction_received', 'photo_added', 'badge_received'
    )
  ),
  constraint xp_events_amount_nonnegative check (amount >= 0)
);

comment on table public.xp_events is
  'What users got XP for. Internal: written by triggers, read through functions only.';

-- What was granted today.
create index xp_events_day_idx on public.xp_events (user_id, kind, created_at);

-- No policies: only security definer functions use this table.
alter table public.xp_events enable row level security;
revoke all on table public.xp_events from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Granting (not callable through the API)
-- ---------------------------------------------------------------------------

-- Records an event of a user, once, with the XP that is left of today's cap.
--
-- Callers that grant to several users do it in the order of their ids, since
-- the lock on each is kept until the end of the transaction.
create or replace function public.grant_xp(
  p_user_id uuid,
  p_kind text,
  p_source_key text
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_amount integer;
  v_cap integer;
  v_today integer;
begin
  -- Most calls are about strokes of a round that already counted.
  if p_user_id is null or exists (
    select 1 from public.xp_events e
    where e.user_id = p_user_id
      and e.kind = p_kind
      and e.source_key = p_source_key
  ) then
    return;
  end if;

  select r.amount, r.daily_cap into strict v_amount, v_cap
  from public.xp_rules() r
  where r.kind = p_kind;

  -- One event at a time per user, so that two at once cannot both take what is
  -- left of the cap.
  perform pg_advisory_xact_lock(hashtextextended('xp:' || p_user_id::text, 0));

  select coalesce(sum(e.amount), 0)::integer into v_today
  from public.xp_events e
  where e.user_id = p_user_id
    and e.kind = p_kind
    and e.created_at >= date_trunc('day', now(), 'UTC');

  insert into public.xp_events (user_id, kind, source_key, amount)
  values (
    p_user_id, p_kind, p_source_key,
    greatest(0, least(v_amount, v_cap - v_today))
  )
  on conflict on constraint xp_events_once_key do nothing;
end;
$$;

-- Names one reaction without saying who gave it.
create or replace function public.reaction_source_key(
  p_post_id uuid,
  p_user_id uuid,
  p_reaction text
)
returns text
language sql
immutable
set search_path = ''
as $$
  select encode(
    sha256(
      convert_to(
        p_post_id::text || ':' || p_user_id::text || ':' || p_reaction, 'UTF8'
      )
    ),
    'hex'
  );
$$;

revoke execute on function public.grant_xp(uuid, text, text) from public, anon, authenticated;
revoke execute on function public.reaction_source_key(uuid, uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Where events happen
-- ---------------------------------------------------------------------------

-- A board was finished: with the last vote, or because someone left.
create or replace function public.handle_board_finished_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_members uuid[] := array(
    select m.user_id
    from public.board_members m
    where m.board_id = new.id
    order by m.user_id
  );
  v_user_id uuid;
begin
  if cardinality(v_members) >= 2 then
    foreach v_user_id in array v_members loop
      perform public.grant_xp(v_user_id, 'board_finished', new.id::text);
    end loop;
  end if;
  return null;
end;
$$;

create trigger boards_xp_after_finish
  after update of status on public.boards
  for each row
  when (old.status = 'active' and new.status = 'finished')
  execute function public.handle_board_finished_xp();

-- Strokes were saved. Those of a round are the drawing its author hands in;
-- the eraser alone draws nothing.
create or replace function public.handle_round_strokes_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_drawn record;
begin
  for v_drawn in
    select distinct s.author_id, s.round_id
    from added s
    where s.round_id is not null
      and s.author_id is not null
      and s.tool <> 'eraser'
    order by s.author_id, s.round_id
  loop
    perform public.grant_xp(
      v_drawn.author_id, 'challenge_round', v_drawn.round_id::text
    );
  end loop;
  return null;
end;
$$;

create trigger board_strokes_xp_after_insert
  after insert on public.board_strokes
  referencing new table as added
  for each statement
  execute function public.handle_round_strokes_xp();

create or replace function public.handle_post_published_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.grant_xp(new.publisher_id, 'post_published', new.id::text);
  return null;
end;
$$;

create trigger posts_xp_after_insert
  after insert on public.posts
  for each row
  execute function public.handle_post_published_xp();

create or replace function public.handle_post_reaction_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_artists uuid[] := array(
    select c.user_id
    from public.post_credits c
    where c.post_id = new.post_id
    order by c.user_id
  );
  v_user_id uuid;
begin
  if new.user_id = any (v_artists) then
    return null;
  end if;
  foreach v_user_id in array v_artists loop
    perform public.grant_xp(
      v_user_id, 'reaction_received',
      public.reaction_source_key(new.post_id, new.user_id, new.reaction)
    );
  end loop;
  return null;
end;
$$;

create trigger post_reactions_xp_after_insert
  after insert on public.post_reactions
  for each row
  execute function public.handle_post_reaction_xp();

create or replace function public.handle_photo_added_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.grant_xp(new.author_id, 'photo_added', new.id::text);
  return null;
end;
$$;

create trigger board_items_xp_after_insert
  after insert on public.board_items
  for each row
  when (new.kind = 'image')
  execute function public.handle_photo_added_xp();

create or replace function public.handle_badge_received_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.grant_xp(
    (select d.author_id from public.challenge_drawings d where d.id = new.drawing_id),
    'badge_received', new.id::text
  );
  return null;
end;
$$;

create trigger challenge_badges_xp_after_insert
  after insert on public.challenge_badges
  for each row
  execute function public.handle_badge_received_xp();

revoke execute on function public.handle_board_finished_xp() from public, anon, authenticated;
revoke execute on function public.handle_round_strokes_xp() from public, anon, authenticated;
revoke execute on function public.handle_post_published_xp() from public, anon, authenticated;
revoke execute on function public.handle_post_reaction_xp() from public, anon, authenticated;
revoke execute on function public.handle_photo_added_xp() from public, anon, authenticated;
revoke execute on function public.handle_badge_received_xp() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- What happened before this migration
-- ---------------------------------------------------------------------------
-- With the keys and the caps of the live events, by the day they happened, so
-- that nothing counts again later. Creating the triggers above locked the
-- tables for writing: no event falls between the two.
--
-- Only what is still there can count. Who left a finished board, reactions
-- that were taken back, and deleted boards, posts and photos are not known.
insert into public.xp_events (user_id, kind, source_key, amount, created_at)
select
  e.user_id, e.kind, e.source_key,
  -- The n-th event of its day gets what the ones before it left.
  greatest(0, least(e.amount, e.daily_cap - (e.n - 1) * e.amount)),
  e.happened_at
from (
  select
    past.user_id, past.kind, past.source_key, past.happened_at,
    r.amount, r.daily_cap,
    row_number() over (
      partition by past.user_id, past.kind,
        date_trunc('day', past.happened_at, 'UTC')
      order by past.happened_at, past.source_key
    )::integer as n
  from (
    select m.user_id, 'board_finished' as kind, b.id::text as source_key,
           b.finished_at as happened_at
    from public.boards b
    join public.board_members m on m.board_id = b.id
    where b.status = 'finished'
      and (
        select count(*) from public.board_members o where o.board_id = b.id
      ) >= 2
    union all
    select s.author_id, 'challenge_round', s.round_id::text, min(s.created_at)
    from public.board_strokes s
    where s.round_id is not null
      and s.author_id is not null
      and s.tool <> 'eraser'
    group by s.author_id, s.round_id
    union all
    select p.publisher_id, 'post_published', p.id::text, p.created_at
    from public.posts p
    where p.publisher_id is not null
    union all
    select c.user_id, 'reaction_received',
           public.reaction_source_key(r.post_id, r.user_id, r.reaction),
           r.created_at
    from public.post_reactions r
    join public.post_credits c on c.post_id = r.post_id
    where not exists (
      select 1 from public.post_credits own
      where own.post_id = r.post_id and own.user_id = r.user_id
    )
    union all
    select i.author_id, 'photo_added', i.id::text, i.created_at
    from public.board_items i
    where i.kind = 'image'
    union all
    select d.author_id, 'badge_received', g.id::text, g.created_at
    from public.challenge_badges g
    join public.challenge_drawings d on d.id = g.drawing_id
    where d.author_id is not null
  ) as past
  join public.xp_rules() r on r.kind = past.kind
) as e
on conflict on constraint xp_events_once_key do nothing;
