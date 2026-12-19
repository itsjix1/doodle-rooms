-- Limits how many board codes a user can try.
--
-- A board code is the only thing needed to join a private board, so guessing
-- must be slow. After join_attempt_limit() failed attempts within
-- join_attempt_window(), join_board_by_code() raises (SQLSTATE P0001)
--
--   too_many_attempts   with the seconds to wait as the error detail
--
-- until the oldest of those attempts leaves the window. Every refusal about
-- the code counts (board_not_found, board_full, board_closed). Joining does
-- not count, and neither do calls refused with too_many_attempts.
--
-- Why join_board_by_code() returns jsonb now: raising an error rolls the
-- whole request back, and the recorded attempt with it. The refusals above
-- are therefore returned, as HTTP status 400 with the body PostgREST sends
-- for a raised exception. API clients cannot tell the difference, so older
-- versions of the app keep working. Callers in SQL get that body as the
-- result instead of an exception.

create table public.board_join_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  attempted_at timestamptz not null default now()
);

comment on table public.board_join_attempts is
  'Recent failed joins by code, for the per-user limit. Internal.';

create index board_join_attempts_user_idx
  on public.board_join_attempts (user_id, attempted_at);

-- Internal: no policies, and only security definer functions use it.
alter table public.board_join_attempts enable row level security;
revoke all on table public.board_join_attempts from public, anon, authenticated;

-- Failed attempts a user has within the window.
create or replace function public.join_attempt_limit()
returns integer
language sql
immutable
set search_path = ''
as $$
  select 10;
$$;

create or replace function public.join_attempt_window()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '10 minutes';
$$;

revoke execute on function public.join_attempt_limit() from public, anon, authenticated;
revoke execute on function public.join_attempt_window() from public, anon, authenticated;

-- The return type changes, which "create or replace" cannot do.
drop function public.join_board_by_code(text);

create function public.join_board_by_code(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_code text := public.normalize_board_code(p_code);
  v_board public.boards;
  v_failed integer;
  v_oldest timestamptz;
  v_refusal text;
begin
  -- One attempt at a time per user, so parallel requests cannot all pass
  -- the count below.
  perform 1 from public.profiles p where p.id = v_user_id for no key update;

  select count(*), min(a.attempted_at) into v_failed, v_oldest
  from public.board_join_attempts a
  where a.user_id = v_user_id
    and a.attempted_at > now() - public.join_attempt_window();

  if v_failed >= public.join_attempt_limit() then
    raise exception 'too_many_attempts' using
      errcode = 'P0001',
      detail = greatest(
        1,
        ceil(extract(epoch from v_oldest + public.join_attempt_window() - now()))
      )::integer::text;
  end if;

  begin
    -- Works for public and private boards alike: knowing the code is the
    -- invitation.
    select * into v_board
    from public.boards b
    where b.code = v_code
    for update;

    if not found then
      raise exception 'board_not_found' using errcode = 'P0001';
    end if;

    return to_jsonb(public.add_board_member(v_board, v_user_id));
  exception
    when raise_exception then
      v_refusal := sqlerrm;
      if v_refusal not in ('board_not_found', 'board_full', 'board_closed') then
        raise;
      end if;
  end;

  insert into public.board_join_attempts (user_id) values (v_user_id);

  perform set_config('response.status', '400', true);
  return jsonb_build_object(
    'code', 'P0001',
    'message', v_refusal,
    'details', null,
    'hint', null
  );
end;
$$;

comment on function public.join_board_by_code(text) is
  'Joins the board with this code. Refusals are returned as an error body with status 400, so the failed attempt is kept.';

revoke execute on function public.join_board_by_code(text) from public, anon;
grant execute on function public.join_board_by_code(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Housekeeping
-- ---------------------------------------------------------------------------

-- Already run every hour by the "expire-inactive-boards" job; it now also
-- forgets join attempts older than a day. Still returns how many boards it
-- expired.
create or replace function public.expire_inactive_boards()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  update public.boards
  set status = 'expired', finished_at = now()
  where status = 'active'
    and last_activity_at <= now() - public.board_inactivity_limit();
  get diagnostics v_count = row_count;

  delete from public.board_join_attempts
  where attempted_at < now() - interval '1 day';

  return v_count;
end;
$$;

revoke execute on function public.expire_inactive_boards() from public, anon, authenticated;

-- The API caches return types.
notify pgrst, 'reload schema';
