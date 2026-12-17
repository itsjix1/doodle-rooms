-- Account completion for users who sign in with a provider other than email
-- (Google).
--
-- Email sign-ups send their profile in the sign-up metadata and the
-- auth.users trigger creates the profile, as before. Users who sign in with
-- Google get no profile from the trigger: the app sends them to an
-- onboarding screen that calls complete_profile(). If they are under the
-- minimum age, the app calls delete_incomplete_account() so that no data
-- about them is kept.
--
-- Errors raised for the app use SQLSTATE P0001 with a stable code as the
-- message (PostgREST returns it as `message`):
--
--   not_authenticated       no signed-in user, or the user no longer exists
--   profile_already_exists  the user already has a profile
--   invalid_birth_date      missing, in the future or before 1900
--   under_minimum_age       younger than 13
--   invalid_username        not 3-20 of a-z, 0-9 and _
--   invalid_display_name    empty or longer than 30 characters
--   invalid_avatar_color    not #RRGGBB
--   username_taken          another profile has this username

-- ---------------------------------------------------------------------------
-- Shared validation
-- ---------------------------------------------------------------------------
-- Same rules as the table constraints and the minimum age trigger, checked
-- up front so callers get a clear error code. The birth date is checked
-- first so that an under-age user is always reported as such, whatever else
-- they entered. Expects an already normalized username (lowercase, trimmed)
-- and a trimmed display name.

create or replace function public.assert_valid_profile_input(
  p_username text,
  p_display_name text,
  p_birth_date date,
  p_avatar_color text default null
)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_birth_date is null
     or p_birth_date > current_date
     or p_birth_date < date '1900-01-01' then
    raise exception 'invalid_birth_date' using errcode = 'P0001';
  end if;

  if p_birth_date > (current_date - interval '13 years')::date then
    raise exception 'under_minimum_age' using errcode = 'P0001';
  end if;

  if p_username is null or p_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'invalid_username' using errcode = 'P0001';
  end if;

  if p_display_name is null
     or p_display_name = ''
     or char_length(p_display_name) > 30 then
    raise exception 'invalid_display_name' using errcode = 'P0001';
  end if;

  if p_avatar_color is not null
     and p_avatar_color !~ '^#[0-9A-Fa-f]{6}$' then
    raise exception 'invalid_avatar_color' using errcode = 'P0001';
  end if;
end;
$$;

revoke execute on function public.assert_valid_profile_input(text, text, date, text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Sign-up trigger: profiles for email sign-ups only
-- ---------------------------------------------------------------------------
-- Email sign-ups behave as before: the profile is created from
-- raw_user_meta_data and any missing or invalid value fails the sign-up.
-- Users from any other provider get no profile here and never fail.

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_username text;
  v_display_name text;
  v_birth_date_text text;
  v_birth_date date;
begin
  -- A missing provider is treated as email so the stricter path applies.
  if coalesce(new.raw_app_meta_data ->> 'provider', 'email') <> 'email' then
    return new;
  end if;

  v_username := lower(btrim(new.raw_user_meta_data ->> 'username'));
  v_display_name := btrim(new.raw_user_meta_data ->> 'display_name');
  v_birth_date_text := btrim(new.raw_user_meta_data ->> 'birth_date');

  if v_birth_date_text is null
     or v_birth_date_text !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'invalid_birth_date' using errcode = 'P0001';
  end if;

  begin
    v_birth_date := v_birth_date_text::date;
  exception when others then
    raise exception 'invalid_birth_date' using errcode = 'P0001';
  end;

  perform public.assert_valid_profile_input(
    v_username, v_display_name, v_birth_date
  );

  -- Table constraints and the minimum age trigger run on this insert too;
  -- a taken username fails here with unique_violation.
  insert into public.profiles (id, username, display_name, birth_date)
  values (new.id, v_username, v_display_name, v_birth_date);

  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- complete_profile: create the signed-in user's profile
-- ---------------------------------------------------------------------------

create or replace function public.complete_profile(
  p_username text,
  p_display_name text,
  p_birth_date date,
  p_avatar_color text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_username text := lower(btrim(p_username));
  v_display_name text := btrim(p_display_name);
  v_avatar_color text := nullif(btrim(p_avatar_color), '');
  v_constraint text;
begin
  if v_user_id is null
     or not exists (select 1 from auth.users u where u.id = v_user_id) then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  if exists (select 1 from public.profiles p where p.id = v_user_id) then
    raise exception 'profile_already_exists' using errcode = 'P0001';
  end if;

  perform public.assert_valid_profile_input(
    v_username, v_display_name, p_birth_date, v_avatar_color
  );

  if exists (select 1 from public.profiles p where p.username = v_username) then
    raise exception 'username_taken' using errcode = 'P0001';
  end if;

  begin
    if v_avatar_color is null then
      insert into public.profiles (id, username, display_name, birth_date)
      values (v_user_id, v_username, v_display_name, p_birth_date);
    else
      insert into public.profiles
        (id, username, display_name, birth_date, avatar_color)
      values
        (v_user_id, v_username, v_display_name, p_birth_date, v_avatar_color);
    end if;
  exception
    -- Lost a race with another request between the checks and the insert.
    when unique_violation then
      get stacked diagnostics v_constraint = constraint_name;
      if v_constraint = 'profiles_pkey' then
        raise exception 'profile_already_exists' using errcode = 'P0001';
      end if;
      raise exception 'username_taken' using errcode = 'P0001';
    -- The user was deleted between the check and the insert.
    when foreign_key_violation then
      raise exception 'not_authenticated' using errcode = 'P0001';
  end;
end;
$$;

revoke execute on function public.complete_profile(text, text, date, text)
  from public, anon;
grant execute on function public.complete_profile(text, text, date, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- delete_incomplete_account: remove a signed-in user that has no profile
-- ---------------------------------------------------------------------------
-- Used when a Google user turns out to be under the minimum age, so that we
-- keep no data about them. Deleting the auth.users row cascades to their
-- identities and sessions. Refuses when a profile exists, so it can never
-- delete a completed account.

create or replace function public.delete_incomplete_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  -- Lock the user row first. A concurrent complete_profile() holds a key
  -- share lock on it until it commits, so this waits for it, and the
  -- profile check below then sees its profile.
  perform 1 from auth.users u where u.id = v_user_id for update;
  if not found then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;

  if exists (select 1 from public.profiles p where p.id = v_user_id) then
    raise exception 'profile_already_exists' using errcode = 'P0001';
  end if;

  delete from auth.users u where u.id = v_user_id;
end;
$$;

revoke execute on function public.delete_incomplete_account() from public, anon;
grant execute on function public.delete_incomplete_account() to authenticated;
