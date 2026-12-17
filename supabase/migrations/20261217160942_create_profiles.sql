-- Profiles: one row per auth user, created automatically on sign-up.
--
-- Privacy plan: birth_date is private. It is readable only by the owner
-- (RLS below) and is never part of any public surface. When the community
-- feature arrives, other users will read profiles through a dedicated public
-- view (for example public.public_profiles with id, username, display_name,
-- avatar_color) that does NOT include birth_date. Do not add a policy that
-- lets other users select from this table directly.

-- ---------------------------------------------------------------------------
-- Table
-- ---------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null,
  display_name text not null,
  avatar_color text not null default '#B9AEF5',
  birth_date date not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint profiles_username_key unique (username),
  -- Lowercase letters, digits and underscore, 3 to 20 characters.
  constraint profiles_username_format
    check (username ~ '^[a-z0-9_]{3,20}$'),
  constraint profiles_display_name_length
    check (
      char_length(display_name) between 1 and 30
      and btrim(display_name) <> ''
    ),
  constraint profiles_avatar_color_format
    check (avatar_color ~ '^#[0-9A-Fa-f]{6}$'),
  -- Sanity floor only. The minimum age rule lives in a trigger because
  -- current_date is not immutable and cannot be used in a CHECK.
  constraint profiles_birth_date_floor
    check (birth_date >= date '1900-01-01')
);

comment on table public.profiles is
  'Private user profile. birth_date must never be exposed to other users.';
comment on column public.profiles.birth_date is
  'Private. Used only to enforce the minimum age of 13.';

-- ---------------------------------------------------------------------------
-- Minimum age (13) trigger
-- ---------------------------------------------------------------------------

create or replace function public.enforce_profile_minimum_age()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.birth_date > current_date then
    raise exception 'birth_date cannot be in the future'
      using errcode = 'check_violation';
  end if;

  if new.birth_date > (current_date - interval '13 years')::date then
    raise exception 'users must be at least 13 years old'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

create trigger profiles_enforce_minimum_age
  before insert or update of birth_date on public.profiles
  for each row
  execute function public.enforce_profile_minimum_age();

-- ---------------------------------------------------------------------------
-- updated_at trigger
-- ---------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row
  execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Create the profile when a user signs up
-- ---------------------------------------------------------------------------
-- Reads username, display_name and birth_date from raw_user_meta_data (sent
-- by the app in signUp(data: ...)). Any missing or invalid value raises an
-- exception, which rolls back the auth.users insert, so the sign-up fails.

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_username text := lower(btrim(new.raw_user_meta_data ->> 'username'));
  v_display_name text := btrim(new.raw_user_meta_data ->> 'display_name');
  v_birth_date_text text := btrim(new.raw_user_meta_data ->> 'birth_date');
  v_birth_date date;
begin
  if v_username is null or v_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'invalid username' using errcode = 'check_violation';
  end if;

  if v_display_name is null
     or char_length(v_display_name) not between 1 and 30 then
    raise exception 'invalid display_name' using errcode = 'check_violation';
  end if;

  if v_birth_date_text is null
     or v_birth_date_text !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'invalid birth_date' using errcode = 'check_violation';
  end if;

  begin
    v_birth_date := v_birth_date_text::date;
  exception when others then
    raise exception 'invalid birth_date' using errcode = 'check_violation';
  end;

  -- Table constraints and the minimum age trigger run on this insert too;
  -- a taken username fails here with unique_violation.
  insert into public.profiles (id, username, display_name, birth_date)
  values (new.id, v_username, v_display_name, v_birth_date);

  return new;
end;
$$;

-- Only the auth system should run this function.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Row level security and privileges
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;

-- Start from nothing, then grant only what the app needs.
revoke all on table public.profiles from anon, authenticated;

grant select on table public.profiles to authenticated;
-- Owners may edit these columns only. id, birth_date and the timestamps are
-- not writable from the client.
grant update (username, display_name, avatar_color)
  on table public.profiles to authenticated;

create policy "Users can view their own profile"
  on public.profiles
  for select
  to authenticated
  using ((select auth.uid()) = id);

create policy "Users can update their own profile"
  on public.profiles
  for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- No insert or delete policies: rows are created by handle_new_user() and
-- removed by the cascade when the auth user is deleted.

-- ---------------------------------------------------------------------------
-- Username availability (used by the sign-up form before an account exists)
-- ---------------------------------------------------------------------------

create or replace function public.is_username_available(name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    lower(btrim(name)) ~ '^[a-z0-9_]{3,20}$'
    and not exists (
      select 1
      from public.profiles p
      where p.username = lower(btrim(name))
    ),
    false
  );
$$;

revoke execute on function public.is_username_available(text) from public;
grant execute on function public.is_username_available(text)
  to anon, authenticated;

-- Internal trigger functions are not meant to be called through the API.
revoke execute on function public.enforce_profile_minimum_age() from public, anon, authenticated;
revoke execute on function public.set_updated_at() from public, anon, authenticated;
