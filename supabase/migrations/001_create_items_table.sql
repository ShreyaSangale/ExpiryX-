-- ExpiryX Milestone 1: Items table and Row Level Security policies
-- Safe to run in Supabase SQL Editor or via Supabase CLI migrations.

create extension if not exists pgcrypto;

create table if not exists public.items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  category text not null,
  expiry_date date not null,
  quantity integer not null default 1,
  notes text,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),

  constraint items_name_not_blank
    check (char_length(btrim(name)) > 0 and char_length(name) <= 120),
  constraint items_category_valid
    check (category in ('Food', 'Medicine', 'Other')),
  constraint items_quantity_positive
    check (quantity > 0),
  constraint items_notes_length
    check (notes is null or char_length(notes) <= 1000)
);

create index if not exists items_user_id_expiry_date_idx
  on public.items (user_id, expiry_date asc);

create or replace function public.set_items_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = timezone('utc', now());
  return new;
end;
$$;

drop trigger if exists trg_items_updated_at on public.items;

create trigger trg_items_updated_at
before update on public.items
for each row
execute function public.set_items_updated_at();

-- Enable Row Level Security so every user can only access their own items.
alter table public.items enable row level security;

drop policy if exists "items_select_own" on public.items;
create policy "items_select_own"
  on public.items
  for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "items_insert_own" on public.items;
create policy "items_insert_own"
  on public.items
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "items_update_own" on public.items;
create policy "items_update_own"
  on public.items
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "items_delete_own" on public.items;
create policy "items_delete_own"
  on public.items
  for delete
  to authenticated
  using (auth.uid() = user_id);
