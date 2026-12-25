-- ExpiryX Milestone 3: Notification preferences, device push tokens, and sent notification audit log.
-- Safe to run after 001_create_items_table.sql and 002_add_item_status_and_realtime.sql.

create or replace function public.set_row_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = timezone('utc', now());
  return new;
end;
$$;

-- 1. Per-user reminder preferences & timezone
create table if not exists public.notification_preferences (
  user_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  remind_7_days boolean not null default true,
  remind_3_days boolean not null default true,
  remind_1_day boolean not null default true,
  remind_on_expiry_day boolean not null default true,
  remind_expired boolean not null default true,
  timezone text not null default 'UTC',
  reminder_hour integer not null default 9 check (reminder_hour between 0 and 23),
  reminder_minute integer not null default 0 check (reminder_minute between 0 and 59),
  updated_at timestamptz not null default timezone('utc', now())
);

drop trigger if exists trg_notification_preferences_updated_at on public.notification_preferences;
create trigger trg_notification_preferences_updated_at
before update on public.notification_preferences
for each row
execute function public.set_row_updated_at();

alter table public.notification_preferences enable row level security;

drop policy if exists "notification_preferences_select_own" on public.notification_preferences;
create policy "notification_preferences_select_own"
  on public.notification_preferences
  for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "notification_preferences_insert_own" on public.notification_preferences;
create policy "notification_preferences_insert_own"
  on public.notification_preferences
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "notification_preferences_update_own" on public.notification_preferences;
create policy "notification_preferences_update_own"
  on public.notification_preferences
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "notification_preferences_delete_own" on public.notification_preferences;
create policy "notification_preferences_delete_own"
  on public.notification_preferences
  for delete
  to authenticated
  using (auth.uid() = user_id);

-- 2. Registered FCM/APNs device tokens
create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  token text not null,
  platform text not null check (platform in ('android', 'ios')),
  timezone text not null default 'UTC',
  is_active boolean not null default true,
  updated_at timestamptz not null default timezone('utc', now()),

  constraint device_tokens_user_token_unique unique (user_id, token)
);

create index if not exists device_tokens_user_active_idx
  on public.device_tokens (user_id, is_active);

drop trigger if exists trg_device_tokens_updated_at on public.device_tokens;
create trigger trg_device_tokens_updated_at
before update on public.device_tokens
for each row
execute function public.set_row_updated_at();

alter table public.device_tokens enable row level security;

drop policy if exists "device_tokens_select_own" on public.device_tokens;
create policy "device_tokens_select_own"
  on public.device_tokens
  for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "device_tokens_insert_own" on public.device_tokens;
create policy "device_tokens_insert_own"
  on public.device_tokens
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "device_tokens_update_own" on public.device_tokens;
create policy "device_tokens_update_own"
  on public.device_tokens
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "device_tokens_delete_own" on public.device_tokens;
create policy "device_tokens_delete_own"
  on public.device_tokens
  for delete
  to authenticated
  using (auth.uid() = user_id);

-- 3. Server-side sent notifications audit & idempotency ledger
create table if not exists public.sent_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  item_id uuid not null references public.items (id) on delete cascade,
  alert_type text not null check (alert_type in ('before_7d', 'before_3d', 'before_1d', 'expiry_day', 'expired')),
  expiry_date date not null,
  idempotency_key text not null unique,
  channel text not null check (channel in ('fcm', 'apns', 'local')),
  title text not null,
  body text not null,
  status text not null check (status in ('sent', 'skipped', 'failed')),
  error_message text,
  sent_at timestamptz not null default timezone('utc', now())
);

create index if not exists sent_notifications_user_sent_at_idx
  on public.sent_notifications (user_id, sent_at desc);

create index if not exists sent_notifications_item_expiry_idx
  on public.sent_notifications (item_id, expiry_date);

alter table public.sent_notifications enable row level security;

drop policy if exists "sent_notifications_select_own" on public.sent_notifications;
create policy "sent_notifications_select_own"
  on public.sent_notifications
  for select
  to authenticated
  using (auth.uid() = user_id);
