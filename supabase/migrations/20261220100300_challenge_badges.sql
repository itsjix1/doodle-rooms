-- Badges for the drawings of a versus round.
--
-- During the reveal each member can give each of the four badges once, to any
-- drawing but their own. Nothing is counted into a ranking. A badge that was
-- given stays, also after its giver left or deleted their account.
--
--   creative   ✨  most creative
--   colors     🎨  best colors
--   funny      😂  made me laugh
--   closest    🎯  closest to the idea
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   invalid_badge          no such badge
--   badges_not_open        not a versus round in its reveal
--   drawing_not_found      no such drawing in this round
--   badge_own_drawing      the caller drew it
--   badge_already_given    the caller gave this badge to another drawing
--
-- and those of *_challenge_rounds.sql.

create table public.challenge_badges (
  id bigint generated always as identity primary key,
  round_id uuid not null,
  board_id uuid not null references public.boards (id) on delete cascade,
  drawing_id uuid not null,
  giver_id uuid references public.profiles (id) on delete set null,
  badge text not null,
  created_at timestamptz not null default now(),

  constraint challenge_badges_badge_check
    check (badge in ('creative', 'colors', 'funny', 'closest')),
  -- Each member gives each badge at most once per round.
  constraint challenge_badges_once_key unique (round_id, giver_id, badge),
  constraint challenge_badges_drawing_fkey
    foreign key (round_id, drawing_id)
    references public.challenge_drawings (round_id, id)
    on delete cascade
);

comment on table public.challenge_badges is
  'Badges given in versus rounds. Read by members, written through give_challenge_badge() only.';

create index challenge_badges_board_idx on public.challenge_badges (board_id);
create index challenge_badges_giver_idx on public.challenge_badges (giver_id);
create index challenge_badges_drawing_idx
  on public.challenge_badges (round_id, drawing_id);

alter table public.challenge_badges enable row level security;
revoke all on table public.challenge_badges from anon, authenticated;
grant select on table public.challenge_badges to authenticated;

create policy "Members can view the badges of their boards"
  on public.challenge_badges
  for select
  to authenticated
  using (public.is_board_member(board_id));

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------

-- As in *_challenge_rounds.sql, plus the drawings of a versus round with
-- their badges, in the order the drawings were started.
create or replace function public.challenge_round_json(p_round_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', r.id,
    'number', r.number,
    'mode', r.mode,
    'minutes', r.minutes,
    'phase', r.phase,
    'candidate_id', r.candidate_id,
    'started_at', r.started_at,
    'ends_at', r.ends_at,
    'extended', r.extended,
    'revision', r.revision,
    'candidates', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', c.id,
          'author_id', c.author_id,
          'mood', c.mood,
          'text_ar', c.text_ar,
          'text_en', c.text_en,
          'own_text', c.own_text,
          'votes', coalesce((
            select jsonb_agg(b.user_id order by b.user_id)
            from public.challenge_ballots b
            where b.round_id = r.id and b.candidate_id = c.id
          ), '[]'::jsonb)
        )
        order by c.seq
      )
      from public.challenge_candidates c
      where c.round_id = r.id
    ), '[]'::jsonb),
    'ready', coalesce((
      select jsonb_agg(b.user_id order by b.user_id)
      from public.challenge_ballots b
      where b.round_id = r.id and b.ready
    ), '[]'::jsonb),
    'extension_votes', coalesce((
      select jsonb_agg(b.user_id order by b.user_id)
      from public.challenge_ballots b
      where b.round_id = r.id and b.wants_extension
    ), '[]'::jsonb),
    'drawings', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', d.id,
          'author_id', d.author_id,
          'badges', coalesce((
            select jsonb_agg(
              jsonb_build_object('badge', g.badge, 'giver_id', g.giver_id)
              order by g.id
            )
            from public.challenge_badges g
            where g.round_id = r.id and g.drawing_id = d.id
          ), '[]'::jsonb)
        )
        order by d.created_at, d.id
      )
      from public.challenge_drawings d
      where d.round_id = r.id
    ), '[]'::jsonb)
  )
  from public.challenge_rounds r
  where r.id = p_round_id;
$$;

revoke execute on function public.challenge_round_json(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Giving
-- ---------------------------------------------------------------------------

-- Gives a badge to a drawing. Giving it to the same drawing again (a retry)
-- changes nothing.
create or replace function public.give_challenge_badge(
  p_round_id uuid,
  p_drawing_id uuid,
  p_badge text
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_round public.challenge_rounds := public.lock_challenge_round(p_round_id, v_user_id);
  v_drawing public.challenge_drawings;
  v_given uuid;
begin
  if p_badge is null or p_badge not in ('creative', 'colors', 'funny', 'closest') then
    raise exception 'invalid_badge' using errcode = 'P0001';
  end if;
  if v_round.mode <> 'versus' or v_round.phase <> 'reveal' then
    raise exception 'badges_not_open' using errcode = 'P0001';
  end if;

  select d.* into v_drawing
  from public.challenge_drawings d
  where d.id = p_drawing_id and d.round_id = p_round_id;
  if not found then
    raise exception 'drawing_not_found' using errcode = 'P0001';
  end if;
  if v_drawing.author_id = v_user_id then
    raise exception 'badge_own_drawing' using errcode = 'P0001';
  end if;

  select g.drawing_id into v_given
  from public.challenge_badges g
  where g.round_id = p_round_id and g.giver_id = v_user_id and g.badge = p_badge;
  if found then
    if v_given <> p_drawing_id then
      raise exception 'badge_already_given' using errcode = 'P0001';
    end if;
    return public.challenge_state_json(v_round.board_id);
  end if;

  insert into public.challenge_badges (round_id, board_id, drawing_id, giver_id, badge)
  values (p_round_id, v_round.board_id, p_drawing_id, v_user_id, p_badge);

  perform public.touch_challenge_round(p_round_id);
  return public.challenge_state_json(v_round.board_id);
end;
$$;

revoke execute on function public.give_challenge_badge(uuid, uuid, text) from public, anon;
grant execute on function public.give_challenge_badge(uuid, uuid, text) to authenticated;

notify pgrst, 'reload schema';
