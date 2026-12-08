-- =====================================================================
-- 003_rpc_rules.sql — Task 2: validasi server membaca aturan dari Pengaturan
-- Jalankan di Supabase SQL Editor (role postgres), SETELAH 001_app_settings.sql.
-- Idempotent (aman diulang). Tidak mengubah struktur tabel, hanya fungsi.
--
-- Sebelumnya hardcoded di server: kapasitas 500, min. 50 porsi, H-7,
-- jam 06:00-18:00, batas batal H-3. Sekarang semua dibaca dari app_settings
-- (sama dengan yang dibaca aplikasi), dengan default = perilaku lama.
-- =====================================================================

-- 1) Inti pembuatan pesanan (dipakai buyer_create_order & create_order)
create or replace function public._place_order(p_buyer uuid, p_sumber text, p_nama text, p_wa text, p_tgl date, p_jam time without time zone, p_alamat text, p_items jsonb, p_notes text[])
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_porsi int; v_total int; v_day int; v_id uuid; v_wa text;
  v_kap  int := coalesce((select value::int from app_settings where key = 'kapasitas_harian'), 500);
  v_min  int := coalesce((select value::int from app_settings where key = 'min_porsi'), 50);
  v_lead int := coalesce((select value::int from app_settings where key = 'lead_time_hari'), 7);
  v_jm   int := coalesce((select value::int from app_settings where key = 'jam_antar_mulai'), 6);
  v_js   int := coalesce((select value::int from app_settings where key = 'jam_antar_selesai'), 18);
begin
  if coalesce(trim(p_nama), '') = '' or coalesce(trim(p_alamat), '') = '' then raise exception 'Nama dan alamat wajib diisi.'; end if;
  v_wa := regexp_replace(coalesce(p_wa, ''), '[\s-]', '', 'g');
  if v_wa !~ '^(\+?62|0)8[0-9]{7,12}$' then raise exception 'Nomor WA tidak valid.'; end if;
  if p_tgl is null or p_tgl < public.today_wib() + v_lead then raise exception 'Tanggal acara minimal H-% dari hari ini.', v_lead; end if;
  if p_jam is null or p_jam < make_time(v_jm, 0, 0) or p_jam > make_time(v_js, 0, 0) then
    raise exception 'Jam antar harus antara %:00 dan %:00.', v_jm, v_js; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0
     or exists (select 1 from jsonb_to_recordset(p_items) as i(menu_id int, qty int)
                where i.qty is null or i.qty <= 0 or not exists (select 1 from public.menus m where m.id = i.menu_id and m.aktif))
  then raise exception 'Item menu tidak valid.'; end if;
  select sum(i.qty), sum(i.qty * m.harga) into v_porsi, v_total
  from jsonb_to_recordset(p_items) as i(menu_id int, qty int) join public.menus m on m.id = i.menu_id;
  if v_porsi < v_min then raise exception 'Minimal % porsi per pesanan (saat ini %).', v_min, v_porsi; end if;
  perform pg_advisory_xact_lock(hashtext('kap:' || p_tgl::text));
  select coalesce(sum(porsi), 0) into v_day from public.orders where tgl = p_tgl and status <> 'Dibatalkan';
  if v_day + v_porsi > v_kap then raise exception 'Ditolak: kapasitas harian % porsi terlampaui (sudah %, tambahan %).', v_kap, v_day, v_porsi; end if;
  insert into public.orders(nama, wa, tgl, jam, alamat, porsi, total, created_by, buyer_id, sumber)
  values (trim(p_nama), v_wa, p_tgl, p_jam, trim(p_alamat), v_porsi, v_total, auth.uid(), p_buyer, p_sumber) returning id into v_id;
  insert into public.order_items(order_id, menu_id, menu_nama, harga, qty)
  select v_id, m.id, m.nama, m.harga, i.qty from jsonb_to_recordset(p_items) as i(menu_id int, qty int) join public.menus m on m.id = i.menu_id;
  insert into public.order_notes(order_id, catatan) select v_id, trim(n) from unnest(coalesce(p_notes, '{}')) n where trim(n) <> '';
  return v_id;
end $function$;

-- 2) Sisa kapasitas untuk buyer (sebelumnya hardcoded 500)
create or replace function public.buyer_availability(p_from date, p_to date)
returns table(tgl date, sisa integer)
language plpgsql
stable security definer
set search_path = public
as $function$
declare
  v_kap int := coalesce((select value::int from app_settings where key = 'kapasitas_harian'), 500);
begin
  if public.my_role() is null or public.my_role() not in ('Buyer', 'Admin') then raise exception 'Akses ditolak untuk peran Anda.' using errcode = '42501'; end if;
  if p_to - p_from > 92 then raise exception 'Rentang maksimal 92 hari.'; end if;
  return query select d::date, greatest(v_kap - coalesce(sum(o.porsi), 0), 0)::int
  from generate_series(p_from, p_to, interval '1 day') d
  left join public.orders o on o.tgl = d::date and o.status <> 'Dibatalkan'
  group by d order by d;
end $function$;

-- 3) Batal oleh buyer (sebelumnya hardcoded H-3)
create or replace function public.buyer_cancel_order(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  o public.orders;
  v_batas int := coalesce((select value::int from app_settings where key = 'batas_batal_hari'), 4);
begin
  if public.my_role() is distinct from 'Buyer' then raise exception 'Akses ditolak untuk peran Anda.' using errcode = '42501'; end if;
  select * into o from public.orders where id = p_id and buyer_id = auth.uid() for update;
  if not found then raise exception 'Pesanan tidak ditemukan.'; end if;
  if o.status in ('Selesai', 'Dibatalkan') then raise exception 'Pesanan berstatus "%" tidak dapat dibatalkan.', o.status; end if;
  if (o.tgl - public.today_wib()) < v_batas then raise exception 'Pesanan tidak dapat dibatalkan mulai H-% dari tanggal acara.', v_batas - 1; end if;
  update public.orders set status = 'Dibatalkan', updated_at = now() where id = p_id;
end $function$;

-- 4) Batal oleh admin (sebelumnya hardcoded H-3)
create or replace function public.cancel_order(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $function$
declare
  o public.orders;
  v_batas int := coalesce((select value::int from app_settings where key = 'batas_batal_hari'), 4);
begin
  if public.my_role() is distinct from 'Admin' then raise exception 'Akses ditolak untuk peran Anda.' using errcode = '42501'; end if;
  select * into o from public.orders where id = p_id for update;
  if not found then raise exception 'Pesanan tidak ditemukan.'; end if;
  if o.status in ('Selesai','Dibatalkan') then raise exception 'Pesanan berstatus "%" tidak dapat dibatalkan.', o.status; end if;
  if (o.tgl - public.today_wib()) < v_batas then raise exception 'Pesanan tidak dapat dibatalkan mulai H-% dari tanggal acara.', v_batas - 1; end if;
  update public.orders set status = 'Dibatalkan', updated_at = now() where id = p_id;
end $function$;

-- 5) Rapikan policy app_settings jadi satu pasang kanonik (konvensi my_role()):
--    hapus policy dobel (bawaan lama + tambahan dari 001), lalu buat ulang
--    policy kanonik supaya hasil akhirnya sama di database lama maupun baru.
drop policy if exists app_settings_admin_insert on public.app_settings;
drop policy if exists app_settings_admin_update on public.app_settings;
drop policy if exists app_settings_read on public.app_settings;
drop policy if exists settings_admin on public.app_settings;
drop policy if exists settings_read on public.app_settings;

create policy settings_admin on public.app_settings
  for all to authenticated
  using (public.my_role() = 'Admin')
  with check (public.my_role() = 'Admin');

create policy settings_read on public.app_settings
  for select to authenticated
  using (true);
