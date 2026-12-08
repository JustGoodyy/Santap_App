begin;
do $$
declare
  customer uuid := gen_random_uuid();
  owner_user uuid := gen_random_uuid();
  another_owner uuid := gen_random_uuid();
  details jsonb := '{"account_type":"owner","nama":"Pemilik Uji","business_name":"Santap","wa":"081234560000"}';
begin
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data)
    values(customer,customer||'@example.test',now(),'{"account_type":"customer","nama":"Pelanggan Uji"}'),
          (owner_user,owner_user||'@example.test',null,details),
          (another_owner,another_owner||'@example.test',now(),details);
  if exists(select from public.shop_staff where user_id in (customer,owner_user)) then
    raise exception 'Customer or unconfirmed account gained membership';
  end if;
  update auth.users set email_confirmed_at=now() where id=owner_user;
  update auth.users set email_confirmed_at=email_confirmed_at where id=owner_user;
  if (select count(distinct s.slug) from public.catering_shops s
      join public.shop_staff m on m.shop_id=s.id and m.user_id=s.owner_id
      join public.profiles p on p.id=m.user_id
      where s.owner_id in(owner_user,another_owner) and m.role='Admin' and p.role='Buyer'
        and s.slug <> 'santap' and s.name='Santap') <> 2 then
    raise exception 'Expected two distinct shops for two verified owners';
  end if;
  if exists(select from public.shop_staff where user_id in(owner_user,another_owner)
            and shop_id='00000000-0000-4000-8000-000000000001') then
    raise exception 'Owner gained access to legacy shop';
  end if;
end $$;
rollback;
