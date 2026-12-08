begin;

-- The existing API addresses one shop. Keep that invariant while old clients
-- and SECURITY DEFINER functions still use unscoped queries.
create table public.catering_shops (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 100),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  created_at timestamptz not null default now()
);
alter table public.catering_shops enable row level security;
revoke all on public.catering_shops from public, anon, authenticated;

insert into public.catering_shops (id, name, slug)
values ('00000000-0000-4000-8000-000000000001', 'Santap', 'santap');

-- Constant defaults preserve existing rows, identifiers and legacy inserts.
do $migration$
declare
  relation text;
  legacy_id constant uuid := '00000000-0000-4000-8000-000000000001';
begin
  foreach relation in array array['orders','menus','app_settings','wa_inbox','wa_outbox'] loop
    execute format('alter table public.%I add column shop_id uuid not null default %L
      references public.catering_shops(id), add constraint %I check (shop_id = %L)',
      relation, legacy_id, relation || '_legacy_shop_only', legacy_id);
  end loop;
end
$migration$;

create index orders_shop_day on public.orders(shop_id, tgl);

create table public.shop_staff (
  shop_id uuid not null references public.catering_shops(id),
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('Admin', 'Produksi', 'Kurir')),
  primary key (shop_id, user_id)
);
create index shop_staff_user on public.shop_staff(user_id);
alter table public.shop_staff enable row level security;
revoke all on public.shop_staff from public, anon, authenticated;
grant select on public.shop_staff to authenticated;
create policy staff_read_own on public.shop_staff for select to authenticated
  using (user_id = (select auth.uid()));

grant select on public.catering_shops to authenticated;
create policy members_read_shop on public.catering_shops for select to authenticated
  using (exists (select 1 from public.shop_staff staff
    where staff.shop_id = catering_shops.id and staff.user_id = (select auth.uid())));

-- Staff created, reassigned or deactivated by the existing user-management
-- endpoint must be reflected in membership during the transition.
create schema if not exists santap_private;
revoke all on schema santap_private from public, anon, authenticated;
create function santap_private.sync_legacy_staff()
returns trigger language plpgsql security definer set search_path = '' as $$
declare legacy_id constant uuid := '00000000-0000-4000-8000-000000000001';
begin
  if new.aktif and new.role in ('Admin', 'Produksi', 'Kurir') then
    insert into public.shop_staff (shop_id, user_id, role)
    values (legacy_id, new.id, new.role)
    on conflict (shop_id, user_id) do update set role = excluded.role;
  else
    delete from public.shop_staff where shop_id = legacy_id and user_id = new.id;
  end if;
  return new;
end $$;
revoke all on function santap_private.sync_legacy_staff() from public, anon, authenticated;
create trigger sync_legacy_staff after insert or update of role, aktif on public.profiles
  for each row execute function santap_private.sync_legacy_staff();

insert into public.shop_staff (shop_id, user_id, role)
select '00000000-0000-4000-8000-000000000001', id, role from public.profiles
where aktif and role in ('Admin','Produksi','Kurir');

commit;
