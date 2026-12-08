begin;

-- Wait for email confirmation before reserving a shop address. The profile
-- trigger runs first on insert and always creates a customer profile.
create function santap_private.register_confirmed_owner() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  details jsonb := new.raw_user_meta_data;
  business text := btrim(details->>'business_name');
  base_slug text;
  shop_slug text;
  new_shop uuid;
begin
  if details->>'account_type' is distinct from 'owner' or new.email_confirmed_at is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.email_confirmed_at is not null then return new; end if;
  if new.email is null or lower(new.email) like '%@katering.app'
     or nullif(btrim(details->>'nama'), '') is null
     or coalesce(details->>'wa','') !~ '^(\+?62|0)8[0-9]{7,12}$'
     or coalesce(length(business),0) not between 1 and 100 then
    raise exception 'Lengkapi nama pemilik, nama usaha, email dan nomor WhatsApp.';
  end if;
  if exists(select 1 from public.catering_shops where owner_id = new.id) then return new; end if;
  base_slug := trim(both '-' from left(regexp_replace(lower(business), '[^a-z0-9]+', '-', 'g'), 48));
  if length(base_slug) < 3 then base_slug := 'katering'; end if;
  shop_slug := base_slug;
  loop
    insert into public.catering_shops(name, slug, owner_id) values (business, shop_slug, new.id)
      on conflict(slug) do nothing returning id into new_shop;
    exit when new_shop is not null;
    shop_slug := base_slug || '-' || left(gen_random_uuid()::text, 8);
  end loop;
  insert into public.shop_staff(shop_id,user_id,role) values(new_shop,new.id,'Admin');
  return new;
end $$;
revoke all on function santap_private.register_confirmed_owner() from public,anon,authenticated;
create trigger zz_santap_owner_registration after insert or update of email_confirmed_at on auth.users
for each row execute function santap_private.register_confirmed_owner();

commit;
