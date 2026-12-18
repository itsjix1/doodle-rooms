-- Hourly job that marks inactive boards as expired (see
-- public.expire_inactive_boards() in 20261217221916_create_boards.sql).
--
-- ALREADY APPLIED on the remote project: pg_cron was enabled from the
-- dashboard and the job was scheduled by hand with
--
--   select cron.schedule('expire-inactive-boards', '17 * * * *',
--                        'select public.expire_inactive_boards()');
--
-- This file only records that state so the repository matches the
-- database. It is idempotent: running it again (or on a fresh project)
-- leaves exactly one job with this name and schedule.

create extension if not exists pg_cron with schema pg_catalog;

-- Drop the job first if it exists, so a changed schedule or command in
-- this file always wins and the job is never listed twice.
do $$
begin
  if exists (
    select 1 from cron.job where jobname = 'expire-inactive-boards'
  ) then
    perform cron.unschedule('expire-inactive-boards');
  end if;
end;
$$;

-- Minute 17 of every hour: off the top of the hour, when other scheduled
-- work tends to pile up.
select cron.schedule(
  'expire-inactive-boards',
  '17 * * * *',
  'select public.expire_inactive_boards()'
);
