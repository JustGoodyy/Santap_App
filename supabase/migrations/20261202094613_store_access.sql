begin;

create function public.current_shop_id() returns uuid language sql stable
set search_path = '' as $$
  select coalesce((nullif(current_setting('request.headers', true),'')::jsonb ->> 'x-santap-shop')::uuid,
    '00000000-0000-4000-8000-000000000001'::uuid)
$$;

alter table public.catering_shops add column owner_id uuid references auth.users(id);
create index shops_owner on public.catering_shops(owner_id) where owner_id is not null;
create policy catalog_lookup on public.catering_shops for select to authenticated using (true);
revoke select on public.catering_shops from authenticated;
grant select (id, name, slug) on public.catering_shops to authenticated;
grant select on public.catering_shops,public.shop_staff to service_role;

create or replace function public.my_role() returns text language sql stable security definer
set search_path = '' as $$
  select case when s.id = '00000000-0000-4000-8000-000000000001' then p.role
              else coalesce(m.role, 'Buyer') end
  from public.profiles p join public.catering_shops s on s.id = public.current_shop_id()
  left join public.shop_staff m on m.user_id = p.id and m.shop_id = s.id
  where p.id = auth.uid() and p.aktif
$$;

create function public.open_shop(p_name text,p_slug text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare result uuid;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and aktif) then
    raise exception 'Masuk dengan akun aktif terlebih dahulu.';
  end if;
  if length(trim(p_slug)) not between 3 and 60 or trim(p_slug) !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
     or length(trim(p_name)) not between 1 and 100 then raise exception 'Nama atau alamat toko tidak valid.'; end if;
  if exists(select 1 from auth.users where id=auth.uid() and lower(email) like '%@katering.app') then
    raise exception 'Gunakan akun email pribadi atau usaha untuk membuka toko. Akun staf internal dikelola oleh toko asal.'; end if;
  insert into public.catering_shops(name, slug, owner_id) values(trim(p_name),trim(p_slug),auth.uid())
    on conflict(slug) do nothing returning id into result;
  if result is null then
    select id into result from public.catering_shops where owner_id=auth.uid() and slug=trim(p_slug);
    if result is null then raise exception 'Alamat toko ini sudah digunakan.'; end if;
  end if;
  insert into public.shop_staff(shop_id,user_id,role) values(result,auth.uid(),'Admin') on conflict do nothing;
  return result;
end $$;

create table santap_private.staff_invites (
  token uuid primary key default gen_random_uuid(), shop_id uuid not null references public.catering_shops,
  role text not null check(role in ('Produksi','Kurir')), expires_at timestamptz not null,
  accepted_by uuid references auth.users
);
revoke all on santap_private.staff_invites from public,anon,authenticated;
create function public.invite_shop_staff(p_role text) returns uuid language plpgsql security definer
set search_path = '' as $$
declare invitation uuid;
begin
  if public.my_role() is distinct from 'Admin' or not exists(select 1 from public.catering_shops
    where id=public.current_shop_id() and owner_id=auth.uid()) then raise exception 'Hanya pemilik toko yang dapat mengundang staf.'; end if;
  insert into santap_private.staff_invites(shop_id,role,expires_at)
    values(public.current_shop_id(),p_role,now()+interval '7 days') returning token into invitation;
  return invitation;
end $$;
create function public.accept_shop_invite(p_token uuid) returns uuid language plpgsql security definer
set search_path = '' as $$
declare invite santap_private.staff_invites;
begin
  if not exists(select 1 from public.profiles where id=auth.uid() and aktif) then raise exception 'Masuk terlebih dahulu.'; end if;
  if exists(select 1 from auth.users where id=auth.uid() and lower(email) like '%@katering.app') then
    raise exception 'Terima undangan dengan akun email pribadi atau usaha.'; end if;
  select * into invite from santap_private.staff_invites where token=p_token for update;
  if not found or (invite.accepted_by is not null and invite.accepted_by <> auth.uid())
    or invite.expires_at <= now() then raise exception 'Undangan tidak berlaku.'; end if;
  insert into public.shop_staff(shop_id,user_id,role) values(invite.shop_id,auth.uid(),invite.role) on conflict do nothing;
  update santap_private.staff_invites set accepted_by=auth.uid() where token=p_token;
  return invite.shop_id;
end $$;
revoke all on function public.open_shop(text,text),public.invite_shop_staff(text),public.accept_shop_invite(uuid) from public, anon;
grant execute on function public.open_shop(text,text),public.invite_shop_staff(text),public.accept_shop_invite(uuid) to authenticated;

-- Legacy clients can keep using upsert(key) on app_settings. New shops have
-- their own keyspace and never inherit the original shop's bank details.
create table public.shop_settings (
  shop_id uuid not null default public.current_shop_id() references public.catering_shops,
  key text not null, value text not null, primary key(shop_id,key),
  check(shop_id <> '00000000-0000-4000-8000-000000000001')
);
alter table public.shop_settings enable row level security;
revoke all on public.shop_settings from public, anon, authenticated;
grant select,insert,update on public.shop_settings to authenticated;
create policy shop_settings_read on public.shop_settings for select to authenticated
  using (shop_id=public.current_shop_id());
create policy shop_settings_admin on public.shop_settings for all to authenticated
  using (shop_id=public.current_shop_id() and public.my_role()='Admin')
  with check (shop_id=public.current_shop_id() and public.my_role()='Admin');
create policy legacy_settings_only on public.app_settings as restrictive to authenticated
  using (shop_id=public.current_shop_id()) with check(shop_id=public.current_shop_id());

-- Existing definer RPCs retain their role checks. Their owner can only see
-- the selected shop, including through joins, aggregates and order updates.
create role santap_shop_ops nologin nobypassrls;
grant santap_shop_ops to current_user;
grant usage on schema public, santap_private to santap_shop_ops;
grant usage,select on all sequences in schema public to santap_shop_ops;
grant usage on sequence public.menus_id_seq to authenticated;
grant select on public.catering_shops,public.menus,public.app_settings,public.shop_settings,
  public.ml_korpus,public.ml_models to santap_shop_ops;
grant select, insert, update on public.orders,public.order_items,public.order_notes,public.order_events,
  public.wa_outbox to santap_shop_ops;
create policy ops_shop_lookup on public.catering_shops for select to santap_shop_ops using(true);
create policy staff_read_team on public.shop_staff for select to authenticated
  using (shop_id=public.current_shop_id() and public.my_role()='Admin');
create policy ops_legacy_settings on public.app_settings for select to santap_shop_ops using(shop_id=public.current_shop_id());
create policy ops_new_settings on public.shop_settings for select to santap_shop_ops using(shop_id=public.current_shop_id());
create view santap_private.app_settings with (security_invoker=true) as
  select key, value from public.app_settings where shop_id=public.current_shop_id()
  union all select key,value from public.shop_settings where shop_id=public.current_shop_id();
revoke all on santap_private.app_settings from public,anon,authenticated;
grant select on santap_private.app_settings to santap_shop_ops;
-- The previous WhatsApp RPC used registered phone numbers for legacy orders.
grant select(id,wa,role) on public.profiles to santap_shop_ops;
create policy ops_legacy_buyer_profile on public.profiles for select to santap_shop_ops
  using (public.current_shop_id()='00000000-0000-4000-8000-000000000001' and role='Buyer');

alter table public.menus drop constraint menus_kode_uniq;
alter table public.menus add unique(shop_id,kode);
do $$
declare t text;
begin
  foreach t in array array['orders','menus','wa_inbox','wa_outbox'] loop
    execute format('alter table public.%I drop constraint %I, alter column shop_id set default public.current_shop_id()',
      t, t || '_legacy_shop_only');
    execute format('create policy shop_boundary on public.%I as restrictive to authenticated
      using (shop_id=public.current_shop_id()) with check (shop_id=public.current_shop_id())', t);
    execute format('create policy ops_store on public.%I to santap_shop_ops using (shop_id=public.current_shop_id())
      with check (shop_id=public.current_shop_id())',t);
  end loop;
  foreach t in array array['order_items','order_notes','order_events'] loop
    execute format('create policy shop_boundary on public.%I as restrictive to authenticated using
      (exists(select 1 from public.orders o where o.id=order_id and o.shop_id=public.current_shop_id()))',t);
    execute format('create policy ops_store on public.%I to santap_shop_ops using
      (exists(select 1 from public.orders o where o.id=order_id and o.shop_id=public.current_shop_id()))',t);
  end loop;
end $$;
create policy legacy_ml_models on public.ml_models as restrictive to authenticated using(public.current_shop_id()='00000000-0000-4000-8000-000000000001');
create policy legacy_ml_corpus on public.ml_korpus as restrictive to authenticated using(public.current_shop_id()='00000000-0000-4000-8000-000000000001');
create policy ops_model on public.ml_models for select to santap_shop_ops using(public.current_shop_id()='00000000-0000-4000-8000-000000000001');
create policy ops_corpus on public.ml_korpus for select to santap_shop_ops using(public.current_shop_id()='00000000-0000-4000-8000-000000000001');
create policy profiles_shop_boundary on public.profiles as restrictive for select to authenticated
  using (id=auth.uid() or exists(select 1 from public.orders o where o.shop_id=public.current_shop_id() and o.buyer_id=profiles.id)
    or exists(select 1 from public.shop_staff m where m.shop_id=public.current_shop_id() and m.user_id=profiles.id));

grant create on schema public to santap_shop_ops;
do $$
declare f record;
begin
  for f in select oid::regprocedure as signature from pg_proc where pronamespace='public'::regnamespace
  and proname = any(array['_move','_operational_capacity','_place_order','admin_dashboard','buyer_availability',
    'buyer_cancel_order','buyer_create_order','buyer_create_order_once','buyer_set_bukti','cancel_order','capacity_calendar',
    'complete_delivery','confirm_payment','create_order','kurir_orders','kurir_riwayat','mark_ready','operational_calendar',
    'ml_cancel_risk','ml_forecast','ml_loyalty','ml_notes_summary','produksi_orders','produksi_rekap',
    'report_issue','set_progress','start_delivery','start_production','wa_cancel_order','wa_order_status','wa_place_order'])
  loop
    execute format('alter function %s owner to santap_shop_ops', f.signature);
    execute format('alter function %s set search_path=santap_private,public,pg_temp', f.signature);
  end loop;
end $$;
revoke create on schema public from santap_shop_ops;
revoke all on function public._move(uuid,text[],text,text[],boolean),
  public._place_order(uuid,text,text,text,date,time,text,jsonb,text[]),
  public._operational_capacity(date,date) from public,anon,authenticated;
do $$
declare f record;
begin
  for f in select oid::regprocedure signature from pg_proc where pronamespace='public'::regnamespace
    and proname in ('wa_cancel_order','wa_order_status','wa_place_order','process_payment_reminders')
  loop
    execute format('revoke all on function %s from public,anon,authenticated', f.signature);
    execute format('grant execute on function %s to service_role', f.signature);
  end loop;
end $$;

create unique index orders_shop_request on public.orders(shop_id,buyer_id,buyer_request_id) where buyer_request_id is not null;
drop index public.orders_buyer_request_unique;

CREATE OR REPLACE FUNCTION public.trg_order_status()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare msg text; v_bank text; v_lanjut text;
begin
  if new.is_simulated then return new; end if;
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then return new; end if;
  select coalesce(max(value) filter (where key = 'bank_nama'), '') || ' ' || coalesce(max(value) filter (where key = 'bank_rekening'), '')
         || ' a.n. ' || coalesce(max(value) filter (where key = 'bank_atas_nama'), '')
    into v_bank from (
      select key,value from public.app_settings where shop_id = new.shop_id
      union all select key,value from public.shop_settings where shop_id = new.shop_id
    ) cfg;
  v_lanjut := case when new.sumber = 'whatsapp' then 'lalu unggah bukti transfer melalui tautan pesanan' else 'lalu kirim bukti bayar' end;
  msg := case new.status
    when 'Menunggu Pembayaran' then 'pesanan Anda telah dicatat. Mohon transfer lunas Rp' || replace(to_char(new.total, 'FM999G999G999'), ',', '.') || ' ke ' || v_bank || ', ' || v_lanjut
    when 'Pesanan Dikonfirmasi' then 'pembayaran Anda telah kami terima, pesanan dikonfirmasi'
    when 'Masuk Jadwal Produksi' then 'pesanan Anda sudah masuk jadwal produksi'
    when 'Sedang Diantar' then 'pesanan Anda sedang diantar'
    when 'Selesai' then 'pesanan telah diterima. Terima kasih!'
    when 'Dibatalkan' then 'pesanan Anda dibatalkan'
    when 'Pengantaran Tertunda' then 'mohon maaf, pengantaran pesanan tertunda. Kami akan segera menghubungi Anda'
  end;
  insert into wa_outbox(shop_id, order_id, to_number, body)
  values (new.shop_id, new.id, new.wa, 'Halo ' || new.nama || ', ' || msg || ' (' || new.kode || ', acara ' || to_char(new.tgl, 'DD-MM-YYYY') || ').');
  insert into order_events(order_id, status, by_user) values (new.id, new.status, auth.uid());
  return new;
end $function$
;

-- Storage requests may arrive without a PostgREST shop header. Resolve the
-- shop from the actual order/menu and the user's membership in that shop.
create function santap_private.storage_access(bucket text, object_name text, writing boolean)
returns boolean language sql stable security definer set search_path='' as $$
  select exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.aktif and (
      (bucket='menu-photos' and exists(select 1 from public.menus m
        join public.shop_staff s on s.shop_id=m.shop_id and s.user_id=p.id and s.role='Admin'
        where m.id::text||'.jpg'=object_name))
      or (bucket in ('bukti-bayar','bukti-antar') and exists(
        select 1 from public.orders o left join public.shop_staff s on s.shop_id=o.shop_id and s.user_id=p.id
        where (o.id::text=split_part(split_part(object_name,'/',2),'.',1))
        and case when writing and bucket='bukti-bayar' then
            o.buyer_id=p.id and object_name=p.id::text||'/'||o.id::text||'.jpg' and o.status='Menunggu Pembayaran'
          when writing then s.role='Kurir' and object_name=p.id::text||'/'||o.id::text||'.jpg' and o.status='Sedang Diantar'
          when bucket='bukti-bayar' then
            (o.buyer_id=p.id and object_name=p.id::text||'/'||o.id::text||'.jpg')
            or (s.role='Admin' and o.bukti_url=object_name and
                (object_name=o.buyer_id::text||'/'||o.id::text||'.jpg' or object_name like 'whatsapp/'||o.id::text||'/%'))
          else (s.role='Kurir' and object_name=p.id::text||'/'||o.id::text||'.jpg')
            or ((s.role='Admin' or o.buyer_id=p.id) and o.bukti_antar_url=object_name)
        end))
    )
  )
$$;
revoke all on function santap_private.storage_access(text,text,boolean) from public,anon;
grant usage on schema santap_private to authenticated;
grant execute on function santap_private.storage_access(text,text,boolean) to authenticated;

do $$
declare p text;
begin
  foreach p in array array['bukti_insert_own','bukti_update_own','bukti_read','antar_insert_own','antar_update_own','antar_read',
    'menu_photos_admin_insert','menu_photos_admin_update','menu_photos_admin_delete'] loop
    execute format('drop policy if exists %I on storage.objects',p);
  end loop;
end $$;
create policy shop_files_read on storage.objects for select to authenticated using (
  bucket_id in ('bukti-bayar','bukti-antar') and santap_private.storage_access(bucket_id,name,false));
create policy shop_files_insert on storage.objects for insert to authenticated with check (
  santap_private.storage_access(bucket_id,name,true));
create policy shop_files_update on storage.objects for update to authenticated
  using(santap_private.storage_access(bucket_id,name,true)) with check(santap_private.storage_access(bucket_id,name,true));
create policy shop_menu_files_delete on storage.objects for delete to authenticated using (
  bucket_id='menu-photos' and santap_private.storage_access(bucket_id,name,true));

-- Every shop needs its own payment destination before accepting paid orders.
create function santap_private.require_checkout_account() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.shop_id <> '00000000-0000-4000-8000-000000000001' and
    (select count(*) from public.shop_settings where shop_id=new.shop_id and key in
      ('bank_nama','bank_rekening','bank_atas_nama') and trim(value)<>'') <> 3 then
    raise exception 'Toko belum mengatur rekening pembayaran.';
  end if;
  return new;
end $$;
revoke all on function santap_private.require_checkout_account() from public,anon,authenticated;
create trigger require_checkout_account before insert on public.orders for each row
execute function santap_private.require_checkout_account();

-- The scheduled job has no customer request header. Select rules from the
-- order's own shop and stamp outgoing messages with the same shop.
create or replace function public.process_payment_reminders()
returns void language plpgsql security definer set search_path='' as $$
declare r record; day_wib date:=public.today_wib(); until_event int;
begin
  if not pg_try_advisory_xact_lock(hashtext('santap.payment.reminders')) then return; end if;
  for r in
    with settings as (
      select shop_id,key,value from public.app_settings
      union all select shop_id,key,value from public.shop_settings
    ), rules as (
      select shop_id,max(value::int) filter(where key='batas_bayar_hari') as deadline,
        bool_or(value='true') filter(where key='ingatkan_bayar') as remind,
        bool_or(value='true') filter(where key='auto_batal_belum_lunas') as cancel
      from settings where key in ('batas_bayar_hari','ingatkan_bayar','auto_batal_belum_lunas') group by shop_id
    )
    select o.*,coalesce(s.deadline,5) deadline,coalesce(s.remind,true) remind,coalesce(s.cancel,false) auto_cancel
    from public.orders o left join rules s on s.shop_id=o.shop_id
    where o.status='Menunggu Pembayaran' and o.bukti_url is null and o.is_simulated is not true
    for update of o
  loop
    until_event:=r.tgl-day_wib;
    if r.remind and until_event in (r.deadline+1,r.deadline+2) and not exists(
      select 1 from public.wa_outbox where order_id=r.id and body like '%pengingat pembayaran%'
        and created_at >= (day_wib::timestamp at time zone 'Asia/Jakarta')
    ) then
      insert into public.wa_outbox(shop_id,order_id,to_number,body) values(r.shop_id,r.id,r.wa,
        'Halo '||r.nama||', pengingat pembayaran untuk '||r.kode||' sebesar Rp'||r.total||
        '. Batas pembayaran '||to_char(r.tgl-r.deadline,'DD-MM-YYYY')||'.');
    end if;
    if r.auto_cancel and until_event<r.deadline then
      update public.orders set status='Dibatalkan',updated_at=now() where id=r.id;
    end if;
  end loop;
end $$;
revoke all on function public.process_payment_reminders() from public,anon,authenticated;
grant execute on function public.process_payment_reminders() to service_role;

commit;
