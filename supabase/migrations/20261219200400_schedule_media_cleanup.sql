-- Hourly job that calls the "media-cleanup" Edge Function, which deletes the
-- image files nobody uses any more (see *_board_media_storage.sql).
--
-- Run this LAST: after deploying the function and adding two Vault secrets
-- (Integrations > Vault in the dashboard; the values never go into this file):
--
--   project_url            https://<project-ref>.supabase.co
--   media_cleanup_secret   the value of the function's MEDIA_CLEANUP_SECRET
--
-- Nothing is sent while one of them is missing or nothing needs deleting.
--
-- The answers of the function are kept for six hours:
--   select * from net._http_response order by created desc limit 5;

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

-- Replaces the job if it is there already.
do $$
begin
  if exists (select 1 from cron.job where jobname = 'media-cleanup') then
    perform cron.unschedule('media-cleanup');
  end if;
end;
$$;

-- At minute 41, away from "expire-inactive-boards" at minute 17.
select cron.schedule(
  'media-cleanup',
  '41 * * * *',
  $job$
  select net.http_post(
    url := rtrim(u.decrypted_secret, '/') || '/functions/v1/media-cleanup',
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-media-cleanup-secret', s.decrypted_secret
    ),
    timeout_milliseconds := 60000
  )
  from vault.decrypted_secrets u, vault.decrypted_secrets s
  where u.name = 'project_url'
    and s.name = 'media_cleanup_secret'
    and exists (select 1 from public.media_cleanup_batch(1));
  $job$
);
