-- ExpiryX Milestone 3: Optional pg_cron schedule for the expiry-checker Edge Function.
-- Run this ONLY after deploying the `expiry-checker` Edge Function and storing
-- `project_url` and `cron_secret` in Supabase Vault (never hardcode secrets).

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Runs every hour at minute 0 so users in any configured timezone receive
-- their reminders at/after their configured local reminder hour without duplicates.
select cron.schedule(
  'expiryx-hourly-expiry-checker',
  '0 * * * *',
  $$
  select
    net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
        || '/functions/v1/expiry-checker',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret')
      ),
      body := '{}'::jsonb
    ) as request_id;
  $$
);
