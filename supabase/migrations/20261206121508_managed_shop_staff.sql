begin;

-- Personal accounts keep their existing signup flow. A managed profile and
-- its shop membership are created together when the Auth transaction commits.
create or replace trigger on_auth_user_created after insert on auth.users
for each row when (new.email is null or lower(new.email) not like '%.staf.katering.app')
execute function public.handle_new_user();

create function santap_private.register_managed_staff() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  details jsonb;
  shop uuid;
  shop_slug text;
  staff_role text;
  handle text := split_part(lower(new.email), '@', 1);
  staff_name text := btrim(new.raw_user_meta_data->>'nama');
begin
  -- GoTrue can attach admin-only app metadata after the initial INSERT.
  select u.raw_app_meta_data->'santap_staff' into details from auth.users u where u.id=new.id;
  shop := (details->>'shop')::uuid;
  staff_role := details->>'role';
  select s.slug into shop_slug from public.catering_shops s
    join public.shop_staff a on a.shop_id=s.id and a.role='Admin'
    join public.profiles p on p.id=a.user_id and p.aktif
    where s.id=shop and a.user_id=(details->>'created_by')::uuid
    for share of s,a,p;
  if shop_slug is null or staff_role is null or staff_role not in ('Produksi','Kurir')
     or handle !~ '^[a-z0-9][a-z0-9_-]{2,19}$'
     or lower(new.email) <> handle || '@' || shop_slug || '.staf.katering.app'
     or coalesce(length(staff_name),0) not between 1 and 100 then
    raise exception 'Pendaftaran staf harus dilakukan oleh admin toko.';
  end if;
  insert into public.profiles(id,username,nama,role,aktif)
    values(new.id,shop_slug||'/'||handle,staff_name,
      case when shop='00000000-0000-4000-8000-000000000001'::uuid then staff_role else 'Buyer' end,true);
  -- The legacy profile trigger may already have inserted this membership.
  insert into public.shop_staff(shop_id,user_id,role) values(shop,new.id,staff_role)
    on conflict(shop_id,user_id) do nothing;
  return null;
end $$;
revoke all on function santap_private.register_managed_staff() from public,anon,authenticated;
create constraint trigger register_managed_staff after insert on auth.users
deferrable initially deferred for each row when (lower(new.email) like '%.staf.katering.app')
execute function santap_private.register_managed_staff();

create function santap_private.check_managed_staff_shop() returns trigger
language plpgsql security definer set search_path = '' as $$
declare home_shop uuid;
begin
  select (u.raw_app_meta_data->'santap_staff'->>'shop')::uuid into home_shop
    from auth.users u where u.id=new.user_id;
  if home_shop is not null and (new.shop_id<>home_shop or new.role not in ('Produksi','Kurir')) then
    raise exception 'Akun staf ini terikat ke toko asalnya.';
  end if;
  return new;
end $$;
revoke all on function santap_private.check_managed_staff_shop() from public,anon,authenticated;
create trigger check_managed_staff_shop before insert or update of shop_id,user_id,role on public.shop_staff
for each row execute function santap_private.check_managed_staff_shop();

commit;
