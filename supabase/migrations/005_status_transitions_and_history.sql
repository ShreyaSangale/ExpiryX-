-- ExpiryX Milestone 4: Support active, used, expired, and discarded statuses
-- with database-level check constraint and transition validation trigger.

do $$
begin
  if exists (
    select 1
    from pg_constraint
    where conname = 'items_status_valid'
      and conrelid = 'public.items'::regclass
  ) then
    alter table public.items drop constraint items_status_valid;
  end if;

  alter table public.items
    add constraint items_status_valid
    check (status in ('active', 'used', 'expired', 'discarded'));
end $$;

alter table public.items
  add column if not exists status_updated_at timestamptz not null default timezone('utc', now());

create or replace function public.validate_item_status_transition()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status is distinct from old.status then
    if old.status in ('used', 'discarded') then
      raise exception 'Invalid status transition from % to %', old.status, new.status
        using errcode = '23514';
    end if;

    if old.status = 'expired' and new.status = 'active' then
      raise exception 'Invalid status transition from % to %', old.status, new.status
        using errcode = '23514';
    end if;

    new.status_updated_at = timezone('utc', now());
  end if;

  return new;
end;
$$;

drop trigger if exists trg_items_validate_status_transition on public.items;

create trigger trg_items_validate_status_transition
before update on public.items
for each row
execute function public.validate_item_status_transition();
