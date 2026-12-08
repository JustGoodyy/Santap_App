begin;
do $$
declare
  owner_a uuid := gen_random_uuid(); owner_b uuid := gen_random_uuid();
  kitchen uuid := gen_random_uuid(); courier uuid := gen_random_uuid();
  legacy_admin uuid := gen_random_uuid(); legacy_staff uuid := gen_random_uuid();
  a uuid; b uuid; slug_a text; slug_b text;
begin
  insert into auth.users(id,email) values(owner_a,owner_a||'@example.test'),
    (owner_b,owner_b||'@example.test'),(legacy_admin,legacy_admin||'@example.test');
  update public.profiles set role='Admin' where id=legacy_admin;
  perform set_config('request.jwt.claim.sub',owner_a::text,true);
  slug_a := 'uji-'||owner_a; a:=public.open_shop('Uji A',slug_a);
  perform set_config('request.jwt.claim.sub',owner_b::text,true);
  slug_b := 'uji-'||owner_b; b:=public.open_shop('Uji B',slug_b);
  insert into auth.users(id,email,raw_user_meta_data) values
    (kitchen,'rina@'||slug_a||'.staf.katering.app','{"nama":"Rina dapur"}'),
    (courier,'rina@'||slug_b||'.staf.katering.app','{"nama":"Rina kurir"}'),
    (legacy_staff,'uji_kurir@santap.staf.katering.app','{"nama":"Kurir toko awal"}');
  update auth.users set raw_app_meta_data=jsonb_build_object('santap_staff',
      jsonb_build_object('shop',a,'role','Produksi','created_by',owner_a)) where id=kitchen;
  update auth.users set raw_app_meta_data=jsonb_build_object('santap_staff',
      jsonb_build_object('shop',b,'role','Kurir','created_by',owner_b)) where id=courier;
  update auth.users set raw_app_meta_data=jsonb_build_object('santap_staff',
      jsonb_build_object('shop','00000000-0000-4000-8000-000000000001','role','Kurir','created_by',legacy_admin)) where id=legacy_staff;
  set constraints all immediate;
  assert (select username=slug_a||'/rina' and role='Buyer' from public.profiles where id=kitchen);
  assert (select username=slug_b||'/rina' from public.profiles where id=courier);
  assert (select role='Kurir' from public.profiles where id=legacy_staff);
  assert (select count(*)=1 from public.shop_staff where user_id=legacy_staff);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',a)::text,true);
  perform set_config('request.jwt.claim.sub',kitchen::text,true);
  assert public.my_role()='Produksi';
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',b)::text,true);
  assert public.my_role()='Buyer';
  perform set_config('request.jwt.claim.sub',courier::text,true);
  assert public.my_role()='Kurir';
  begin
    insert into auth.users(id,email,raw_user_meta_data) values(gen_random_uuid(),
      'other@'||slug_a||'.staf.katering.app','{"nama":"Test"}');
    raise exception 'Akun tanpa pendaftaran admin tidak boleh dibuat' using errcode='23514';
  exception when raise_exception then
    if sqlerrm <> 'Pendaftaran staf harus dilakukan oleh admin toko.' then raise; end if;
  end;
  begin
    insert into auth.users(id,email,raw_user_meta_data,raw_app_meta_data) values(gen_random_uuid(),
      'kurir@'||slug_a||'.staf.katering.app','{"nama":"Staf uji"}',
      jsonb_build_object('santap_staff',jsonb_build_object('shop',a,'role','Kurir','created_by',owner_b)));
    raise exception 'Admin hanya boleh mendaftarkan staf di tokonya sendiri' using errcode='23514';
  exception when raise_exception then
    if sqlerrm <> 'Pendaftaran staf harus dilakukan oleh admin toko.' then raise; end if;
  end;
  perform set_config('request.jwt.claim.sub',owner_b::text,true);
  perform set_config('santap_test.kitchen',kitchen::text,true);
  perform set_config('santap_test.courier',courier::text,true);
end $$;
set local role authenticated;
do $$ begin
  assert exists(select from public.shop_staff m join public.profiles p on p.id=m.user_id
    where m.user_id=current_setting('santap_test.courier')::uuid and m.shop_id=public.current_shop_id());
  assert not exists(select from public.shop_staff m where m.user_id=current_setting('santap_test.kitchen')::uuid);
end $$;
rollback;
