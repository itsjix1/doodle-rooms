-- Community gallery: moderation.
--
-- For the Supabase SQL editor, or a server with the secret key. Nothing here
-- can be called or read by the app's users. docs/MODERATION.md has the SQL for
-- each task.
--
-- Errors (SQLSTATE P0001, code as the message): post_not_found,
-- user_not_found, invalid_action, post_withdrawn.

-- Posts that wait for a decision: everything that is hidden, and everything
-- with reports nobody decided about yet. That includes withdrawn posts, so
-- withdrawing one does not take it out of the moderator's sight. Hidden posts
-- first, then the most reported.
create view public.moderation_queue
with (security_invoker = true)
as
select
  p.id as post_id,
  p.status,
  p.kind,
  p.created_at as published_at,
  p.publisher_id,
  (select f.username from public.profiles f where f.id = p.publisher_id)
    as publisher,
  open_reports.total as open_reports,
  open_reports.reasons,
  open_reports.last_at as last_reported_at
from public.posts p
cross join lateral (
  select
    coalesce(sum(by_reason.n), 0)::integer as total,
    coalesce(jsonb_object_agg(by_reason.reason, by_reason.n), '{}'::jsonb)
      as reasons,
    max(by_reason.last_at) as last_at
  from (
    select r.reason, count(*) as n, max(r.created_at) as last_at
    from public.post_reports r
    where r.post_id = p.id and r.reviewed_at is null
    group by r.reason
  ) as by_reason
) as open_reports
where p.status = 'hidden' or open_reports.total > 0
order by (p.status = 'hidden') desc, open_reports.total desc, p.created_at;

comment on view public.moderation_queue is
  'Posts waiting for a moderator. Not readable by the app''s users.';

revoke all on table public.moderation_queue from public, anon, authenticated;
grant select on table public.moderation_queue to service_role;

-- Decides about a post and closes its reports. Returns the new status.
--
--   restore   shows it again (also after it was removed); on a post that is
--             visible it only closes the reports
--   remove    takes it down
--
-- A withdrawn post stays withdrawn: 'remove' closes its reports, 'restore'
-- raises post_withdrawn.
create or replace function public.moderate_post(p_post_id uuid, p_action text)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  if p_action is null or p_action not in ('restore', 'remove') then
    raise exception 'invalid_action' using errcode = 'P0001';
  end if;

  select p.status into v_status
  from public.posts p
  where p.id = p_post_id
  for update;
  if not found then
    raise exception 'post_not_found' using errcode = 'P0001';
  end if;

  if v_status = 'withdrawn' then
    if p_action = 'restore' then
      raise exception 'post_withdrawn' using errcode = 'P0001';
    end if;
  else
    v_status := case p_action when 'restore' then 'published' else 'removed' end;
    update public.posts p
    set status = v_status, status_changed_at = now()
    where p.id = p_post_id and p.status <> v_status;
  end if;

  update public.post_reports r
  set reviewed_at = now()
  where r.post_id = p_post_id and r.reviewed_at is null;

  return v_status;
end;
$$;

-- Blocks a user from publishing and reporting until p_until ('infinity' for
-- good). Null, or a time in the past, lifts the ban. Their posts stay: remove
-- them one by one.
create or replace function public.set_publish_ban(
  p_user_id uuid,
  p_until timestamptz
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  update public.profiles p
  set publish_banned_until = p_until
  where p.id = p_user_id;
  if not found then
    raise exception 'user_not_found' using errcode = 'P0001';
  end if;
end;
$$;

revoke execute on function public.moderate_post(uuid, text) from public, anon, authenticated;
revoke execute on function public.set_publish_ban(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.moderate_post(uuid, text) to service_role;
grant execute on function public.set_publish_ban(uuid, timestamptz) to service_role;

notify pgrst, 'reload schema';
