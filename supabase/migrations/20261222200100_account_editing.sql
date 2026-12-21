-- Account editing: changing the username, and the language of the app.
--
-- Usernames can be changed once in username_cooldown(). Until now users had
-- the privilege to update the column directly (no app version did): it is
-- taken away, so that change_username() is the only way.
--
-- The display name keeps its update privilege. The checks of the table apply
-- the rules of the sign-up to it.
--
-- New error codes (SQLSTATE P0001, code as the message):
--
--   username_cooldown   changed too recently; the error detail is the seconds
--                       to wait
--   invalid_language    not ar or en
--
-- and, as before: not_authenticated, profile_required, invalid_username,
-- username_taken.

-- Neither column is writable for users: their update privilege names other
-- columns only.
alter table public.profiles
  add column username_changed_at timestamptz,
  add column language text,
  add constraint profiles_language_check check (language in ('ar', 'en'));

comment on column public.profiles.username_changed_at is
  'Last change with change_username(); null when it is still the first one.';
comment on column public.profiles.language is
  'Language chosen in the app; null while the user has not chosen one.';

revoke update (username) on table public.profiles from authenticated;

create or replace function public.username_cooldown()
returns interval
language sql
immutable
set search_path = ''
as $$
  select interval '30 days';
$$;

revoke execute on function public.username_cooldown() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- change_username
-- ---------------------------------------------------------------------------

-- Changes the caller's own username, with the rules of the sign-up. Usernames
-- are stored in lower case, so they are unique whatever case was typed.
-- "Changing" to the current one (a retry) does nothing and does not start the
-- wait.
create or replace function public.change_username(p_username text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
  v_username text := lower(btrim(p_username));
  v_current text;
  v_next timestamptz;
begin
  if v_username is null or v_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'invalid_username' using errcode = 'P0001';
  end if;

  -- Locked, so that two requests at once cannot both pass the wait.
  select p.username, p.username_changed_at + public.username_cooldown()
  into v_current, v_next
  from public.profiles p
  where p.id = v_user_id
  for update;

  if v_username = v_current then
    return;
  end if;

  if v_next > now() then
    raise exception 'username_cooldown' using
      errcode = 'P0001',
      detail = greatest(1, ceil(extract(epoch from v_next - now())))::bigint::text;
  end if;

  if exists (select 1 from public.profiles p where p.username = v_username) then
    raise exception 'username_taken' using errcode = 'P0001';
  end if;

  begin
    update public.profiles p
    set username = v_username, username_changed_at = now()
    where p.id = v_user_id;
  exception
    -- Someone else took it between the check and the update.
    when unique_violation then
      raise exception 'username_taken' using errcode = 'P0001';
  end;
end;
$$;

revoke execute on function public.change_username(text) from public, anon;
grant execute on function public.change_username(text) to authenticated;

-- ---------------------------------------------------------------------------
-- set_language
-- ---------------------------------------------------------------------------

-- Remembers the language the caller chose, for their other devices.
create or replace function public.set_language(p_language text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := public.require_board_user();
begin
  if p_language is null or p_language not in ('ar', 'en') then
    raise exception 'invalid_language' using errcode = 'P0001';
  end if;

  update public.profiles p
  set language = p_language
  where p.id = v_user_id;
end;
$$;

revoke execute on function public.set_language(text) from public, anon;
grant execute on function public.set_language(text) to authenticated;

notify pgrst, 'reload schema';
