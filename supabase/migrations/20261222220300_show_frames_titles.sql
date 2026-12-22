-- Frames and titles next to the avatars of others: the members of a board, and
-- the credits of a community post.
--
-- Both are only the ids of public.rewards; the app knows what they look like
-- and ignores one it does not know. App versions up to 1.3.1 ignore the new
-- fields.
--
-- In the community they are part of the avatar, which only comes with a credit
-- that shows its name (see *_community_avatar_map.sql). A credit without a name
-- has no key, so nothing says what "another artist" wears.

-- As in *_avatars.sql, plus the frame and the title. The columns of a function
-- can only change by creating it again.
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
  avatar_strokes jsonb,
  equipped_frame text,
  equipped_title text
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
         p.avatar_color, p.avatar_kind, p.avatar_preset, p.avatar_strokes,
         p.equipped_frame, p.equipped_title
  from public.board_members m
  join public.profiles p on p.id = m.user_id
  where m.board_id = p_board_id
  order by m.joined_at, m.user_id;
end;
$$;

revoke execute on function public.get_board_members(uuid) from public, anon;
grant execute on function public.get_board_members(uuid) to authenticated;

-- As in *_community_avatar_map.sql, plus the frame and the title. The key of an
-- avatar is a hash of all of it, so it changes with them.
create or replace function public.avatar_json(p_profile public.profiles)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'avatar_color', p_profile.avatar_color,
    'avatar_kind', p_profile.avatar_kind,
    'avatar_preset', p_profile.avatar_preset,
    'avatar_strokes', p_profile.avatar_strokes,
    'equipped_frame', p_profile.equipped_frame,
    'equipped_title', p_profile.equipped_title
  );
$$;

revoke execute on function public.avatar_json(public.profiles) from public, anon, authenticated;

notify pgrst, 'reload schema';
