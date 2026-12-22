-- One idea a day, the same for everyone.
--
-- A day is a day in UTC. Its idea is picked by the first call of that day, at
-- random from the ideas of challenge rounds (public.challenge_prompts), which
-- are changed with SQL only: what members write themselves is never in there.
-- No idea comes a second time before every active one had its day. An idea that
-- is added later joins the cycle that is running; one that is retired is not
-- picked any more.
--
-- A board can be opened with the idea of the day. It is a board like any other,
-- with a note of the idea its members see. Nothing is counted: no XP, no days
-- in a row, no record of who opened one or saw the idea.
--
-- Clients have no access to the tables below. They use:
--
--   get_daily_idea()      the idea of today
--   create_idea_board()   a free board with that idea
--   get_board_idea()      the idea of a board, for its members
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   idea_not_available    not the idea of today or yesterday
--
-- and those of create_board().

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.daily_ideas (
  day date primary key,
  -- Null once the idea was deleted from the list; the text stays.
  prompt_id bigint references public.challenge_prompts (id) on delete set null,
  mood text not null,
  text_ar text not null,
  text_en text not null,
  -- Counts how often the list started over. No idea is twice in one cycle.
  cycle integer not null,

  constraint daily_ideas_once_per_cycle unique (cycle, prompt_id),
  constraint daily_ideas_cycle_positive check (cycle >= 1)
);

comment on table public.daily_ideas is
  'The idea of each day (UTC). Internal: written and read through functions only.';

create index daily_ideas_prompt_idx on public.daily_ideas (prompt_id);

create table public.board_ideas (
  board_id uuid primary key references public.boards (id) on delete cascade,
  day date not null references public.daily_ideas (day)
);

comment on table public.board_ideas is
  'Boards that were opened with the idea of a day. Internal: read through functions only.';

create index board_ideas_day_idx on public.board_ideas (day);

-- No policies: only security definer functions use these tables.
alter table public.daily_ideas enable row level security;
alter table public.board_ideas enable row level security;

revoke all on table public.daily_ideas from public, anon, authenticated;
revoke all on table public.board_ideas from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Internal helpers (not callable through the API)
-- ---------------------------------------------------------------------------

-- The idea of a day, picked now if the day has none. Null when every idea was
-- retired.
create or replace function public.idea_of_day(p_day date)
returns public.daily_ideas
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_idea public.daily_ideas;
  v_cycle integer;
begin
  select d.* into v_idea from public.daily_ideas d where d.day = p_day;
  if found then
    return v_idea;
  end if;

  -- The first two calls of a day may come together.
  perform pg_advisory_xact_lock(hashtextextended('daily_idea', 0));
  select d.* into v_idea from public.daily_ideas d where d.day = p_day;
  if found then
    return v_idea;
  end if;

  select coalesce(max(d.cycle), 1) into v_cycle from public.daily_ideas d;
  if not exists (
    select 1 from public.challenge_prompts p
    where p.active and not exists (
      select 1 from public.daily_ideas d
      where d.cycle = v_cycle and d.prompt_id = p.id
    )
  ) then
    v_cycle := v_cycle + 1;
  end if;

  insert into public.daily_ideas (day, prompt_id, mood, text_ar, text_en, cycle)
  select p_day, p.id, p.mood, p.text_ar, p.text_en, v_cycle
  from public.challenge_prompts p
  where p.active
    and not exists (
      select 1 from public.daily_ideas d
      where d.cycle = v_cycle and d.prompt_id = p.id
    )
  order by
    -- A new cycle does not start with the idea the last one ended with, unless
    -- there is no other.
    p.id is not distinct from (
      select d.prompt_id from public.daily_ideas d
      where d.day < p_day
      order by d.day desc
      limit 1
    ),
    random()
  limit 1
  returning * into v_idea;
  return v_idea;
end;
$$;

create or replace function public.daily_idea_json(p_idea public.daily_ideas)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case when p_idea.day is not null then jsonb_build_object(
    'day', p_idea.day,
    'mood', p_idea.mood,
    'text_ar', p_idea.text_ar,
    'text_en', p_idea.text_en
  ) end;
$$;

revoke execute on function public.idea_of_day(date) from public, anon, authenticated;
revoke execute on function public.daily_idea_json(public.daily_ideas) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- For the app
-- ---------------------------------------------------------------------------

-- The idea of today: day, mood, text_ar and text_en. Null when there is none.
create or replace function public.get_daily_idea()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.require_board_user();
  return public.daily_idea_json(
    public.idea_of_day((now() at time zone 'UTC')::date)
  );
end;
$$;

-- Opens a free board with the idea of p_day. Yesterday's is taken too: the day
-- may have ended while the user was looking at it.
create or replace function public.create_idea_board(
  p_day date,
  p_title text,
  p_max_players integer,
  p_visibility text
)
returns public.boards
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'UTC')::date;
  v_board public.boards;
begin
  perform public.require_board_user();
  if p_day is null
     or p_day not between v_today - 1 and v_today
     or not exists (select 1 from public.daily_ideas d where d.day = p_day) then
    raise exception 'idea_not_available' using errcode = 'P0001';
  end if;

  -- All rules of a new board, also how many somebody can have.
  v_board := public.create_board('free', p_title, p_max_players, p_visibility);
  insert into public.board_ideas (board_id, day) values (v_board.id, p_day);
  return v_board;
end;
$$;

-- The idea a board was opened with, or null.
create or replace function public.get_board_idea(p_board_id uuid)
returns jsonb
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
  return (
    select public.daily_idea_json(d)
    from public.board_ideas i
    join public.daily_ideas d on d.day = i.day
    where i.board_id = p_board_id
  );
end;
$$;

revoke execute on function public.get_daily_idea() from public, anon;
revoke execute on function public.create_idea_board(date, text, integer, text) from public, anon;
revoke execute on function public.get_board_idea(uuid) from public, anon;
grant execute on function public.get_daily_idea() to authenticated;
grant execute on function public.create_idea_board(date, text, integer, text) to authenticated;
grant execute on function public.get_board_idea(uuid) to authenticated;

notify pgrst, 'reload schema';
