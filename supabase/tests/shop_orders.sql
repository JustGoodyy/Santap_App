-- Run on a disposable database after all migrations. All fixture writes roll back.
begin;
insert into auth.users(id,email) values
  ('aa000000-0000-4000-8000-000000000001','a@example.test'),
  ('bb000000-0000-4000-8000-000000000002','b@example.test'),
  ('cc000000-0000-4000-8000-000000000003','c@example.test'),
  ('dd000000-0000-4000-8000-000000000004','d@example.test');
insert into public.profiles(id,username,nama,role,aktif) select id, left(id::text,8),email,'Buyer',true
from auth.users where email in ('a@example.test','b@example.test','c@example.test','d@example.test')
on conflict(id) do nothing;
set local role authenticated;
do $$
declare
  a uuid; b uuid; ayam int; ikan int; ayam_b int; o uuid; r uuid; invite uuid;
  d date:=public.today_wib()+14; receipt jsonb; recap jsonb;
  owner_a text:='aa000000-0000-4000-8000-000000000001'; owner_b text:='bb000000-0000-4000-8000-000000000002';
  buyer text:='cc000000-0000-4000-8000-000000000003'; kitchen text:='dd000000-0000-4000-8000-000000000004';
begin
  perform set_config('request.jwt.claim.sub',owner_a,true);
  a:=public.open_shop('Dapur A','test-dapur-a');
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',a)::text,true);
  assert public.my_role()='Admin';
  insert into shop_settings(key,value) values ('bank_nama','A'),('bank_rekening','100'),('bank_atas_nama','Tes'),('kapasitas_harian','400');
  insert into menus(nama,kode,harga) values('Ayam','AYAM',10000) returning id into ayam;
  insert into menus(nama,kode,harga) values('Ikan','IKAN',10000) returning id into ikan;
  invite:=public.invite_shop_staff('Produksi');

  perform set_config('request.jwt.claim.sub',owner_b,true);
  b:=public.open_shop('Dapur B','test-dapur-b');
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',b)::text,true);
  insert into menus(nama,kode,harga) values('Ayam B','AYAM',20000) returning id into ayam_b;
  assert (select count(*) from menus)=1;
  assert (select count(*) from shop_settings)=0;
  assert not exists(select 1 from app_settings);
  perform set_config('request.jwt.claim.sub',buyer,true);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',a)::text,true);
  receipt:=public.buyer_create_order_once('eeeeeeee-0000-4000-8000-000000000001','Pelanggan','081234567890',d,'10:00','Aula',
    jsonb_build_array(jsonb_build_object('menu_id',ayam,'qty',300),jsonb_build_object('menu_id',ikan,'qty',100)),'{}');
  select id into strict o from orders where kode=receipt->>'kode';
  assert santap_private.storage_access('bukti-bayar',buyer||'/'||o::text||'.jpg',true);
  perform buyer_set_bukti(o,buyer||'/'||o::text||'.jpg');
  assert (select sisa from buyer_availability(d,d))=0;
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',b)::text,true);
  assert not exists(select 1 from orders where id=o);
  assert (select sisa from buyer_availability(d,d))=500;
  perform set_config('request.jwt.claim.sub',owner_b,true);
  assert (select porsi from operational_calendar(d,d))=0, 'Calendar must only count the selected shop';
  assert not exists(select 1 from public.profiles where id=buyer::uuid), 'Another shop must not see the customer profile';
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',a)::text,true);
  assert public.my_role()='Buyer', 'Visiting another shop must not grant an admin role';
  assert not exists(select 1 from public.orders where id=o), 'Visiting another shop must not expose its orders';
  assert not exists(select 1 from public.profiles where id=buyer::uuid), 'Visiting another shop must not expose customer details';
  assert not santap_private.storage_access('bukti-bayar',buyer||'/'||o::text||'.jpg',false);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',b)::text,true);
  begin perform confirm_payment(o); raise exception 'Expected inaccessible order' using errcode='XX000';
  exception when raise_exception then null; end;

  perform set_config('request.jwt.claim.sub',owner_a,true);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',a)::text,true);
  assert exists(select 1 from public.profiles where id=buyer::uuid), 'Owner should see their ordering customer';
  assert santap_private.storage_access('bukti-bayar',buyer||'/'||o::text||'.jpg',false);
  assert (produksi_rekap(d)->>'porsi')::int=0;
  perform confirm_payment(o);
  perform set_config('request.jwt.claim.sub',buyer,true);
  r:=request_order_revision(o,jsonb_build_array(jsonb_build_object('menu_id',ayam,'qty',280),jsonb_build_object('menu_id',ikan,'qty',120)));
  assert (select qty from order_items where order_id=o and menu_id=ayam)=300;
  perform set_config('request.jwt.claim.sub',owner_a,true);
  perform decide_order_revision(r,true,false);
  perform decide_order_revision(r,true,false);
  assert (select count(*) from wa_outbox where order_id=o)>0;
  perform set_config('request.jwt.claim.sub',buyer,true);
  r:=request_order_revision(o,jsonb_build_array(jsonb_build_object('menu_id',ayam,'qty',401)));
  perform set_config('request.jwt.claim.sub',owner_a,true);
  begin perform decide_order_revision(r,true,true); raise exception 'Expected capacity check' using errcode='XX000';
  exception when raise_exception then assert sqlerrm='Tambahan porsi melebihi kapasitas toko.'; end;
  assert (select porsi=400 from orders where id=o);
  perform decide_order_revision(r,false,false);
  select id into strict r from order_revisions where order_id=o and state='approved';
  perform set_config('request.jwt.claim.sub',kitchen,true);
  assert accept_shop_invite(invite)=a;
  assert public.my_role()='Produksi';
  recap:=produksi_rekap(d);
  assert (recap->>'porsi')::int=400 and recap->'menu' @> '[{"menu":"Ayam","porsi":280},{"menu":"Ikan","porsi":120}]'::jsonb;
  perform acknowledge_order_revision(r);
  assert (select history->>'read_at' is not null and not (history ? 'after_total')
    from kitchen_order_revisions(o) history where history->>'id'=r::text);
  perform set_config('request.jwt.claim.sub',owner_b,true);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',b)::text,true);
  assert not exists(select 1 from order_revisions);
  assert not exists(select 1 from wa_outbox where order_id=o);
  assert (produksi_rekap(d)->>'porsi')::int=0;
end $$;
reset role;
do $$
declare a uuid; m int; day_wib date:=public.today_wib()+14; rec jsonb; fake uuid;
begin
  select id into strict a from catering_shops where slug='test-dapur-a';
  select id into strict m from menus where shop_id=a and kode='AYAM';
  insert into orders(shop_id,nama,wa,tgl,alamat,porsi,total,is_simulated,status)
    values(a,'Simulasi','081234567891',day_wib,'Aula',100,1000000,true,'Pesanan Dikonfirmasi') returning id into fake;
  insert into order_items(order_id,menu_id,menu_nama,qty,harga) values(fake,m,'Ayam',100,10000);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',a)::text,true);
  perform set_config('request.jwt.claim.sub','aa000000-0000-4000-8000-000000000001',true);
  rec:=produksi_rekap(day_wib);
  assert (rec->>'porsi')::int=400 and (rec->>'pesanan')::int=1, 'Simulated order counted in kitchen recap';
  assert not exists(select 1 from produksi_orders() where id=fake), 'Simulated order appeared in kitchen queue';
  perform set_config('santap_test.shop_a',a::text,true);
  perform set_config('santap_test.shop_b',(select id::text from catering_shops where slug='test-dapur-b'),true);
  perform set_config('santap_test.menu_a',m::text,true);
end $$;
set local role service_role;
do $$
declare phone text:='6281234567899'; d date:=public.today_wib()+15; o uuid; code text;
begin
  perform set_config('request.jwt.claim.sub','',true);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',current_setting('santap_test.shop_a'))::text,true);
  o:=wa_place_order(p_wa=>phone,p_nama=>'Contoh WhatsApp',p_alamat=>'Aula',p_tgl=>d,p_jam=>'10:00',
    p_items=>jsonb_build_array(jsonb_build_object('menu_id',current_setting('santap_test.menu_a')::int,'qty',50)));
  select kode into strict code from wa_order_status(p_wa=>phone,p_kode=>null);
  perform set_config('santap_test.wa_order',o::text,true);
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',current_setting('santap_test.shop_b'))::text,true);
  assert not exists(select 1 from wa_order_status(p_wa=>phone,p_kode=>code)), 'WhatsApp status crossed shops';
end $$;
reset role;
do $$
begin
  assert exists(select 1 from public.wa_outbox where order_id=current_setting('santap_test.wa_order')::uuid
    and shop_id=current_setting('santap_test.shop_a')::uuid and body like '%A 100 a.n. Tes%'),
    'WhatsApp invoice must use the ordering shop and its bank account';
end $$;
rollback;
