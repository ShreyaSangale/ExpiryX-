-- ExpiryX Milestone 2: Add item lifecycle status and enable Supabase Realtime.
-- Safe to run after 001_create_items_table.sql in Supabase SQL Editor.

alter table public.items
  add column if not exists status text not null default 'active';

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'items_status_valid'
      and conrelid = 'public.items'::regclass
  ) then
    alter table public.items
      add constraint items_status_valid
      check (status in ('active', 'used', 'discarded'));
  end if;
end $$;

create index if not exists items_user_id_status_expiry_idx
  on public.items (user_id, status, expiry_date asc);

-- Enable Postgres Changes realtime events for public.items.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'items'
    ) then
      alter publication supabase_realtime add table public.items;
    end if;
  end if;
end $$;
