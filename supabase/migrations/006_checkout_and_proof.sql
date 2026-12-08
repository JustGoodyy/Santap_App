begin;

create or replace function public._operational_capacity(p_from date, p_to date)
returns table(tgl date, porsi bigint) language sql stable set search_path = public as $$
  select d::date, coalesce(sum(o.porsi), 0)::bigint
  from generate_series(p_from, p_to, interval '1 day') d
  left join public.orders o on o.tgl = d::date
    and o.status <> 'Dibatalkan' and o.is_simulated is not true
  group by d order by d
$$;
revoke all on function public._operational_capacity(date,date) from public, anon, authenticated;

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
  select c.porsi into v_day from public._operational_capacity(p_tgl, p_tgl) c;
  if v_day + v_porsi > v_kap then raise exception 'Ditolak: kapasitas harian % porsi terlampaui (sudah %, tambahan %).', v_kap, v_day, v_porsi; end if;
  insert into public.orders(nama, wa, tgl, jam, alamat, porsi, total, created_by, buyer_id, sumber)
  values (trim(p_nama), v_wa, p_tgl, p_jam, trim(p_alamat), v_porsi, v_total, auth.uid(), p_buyer, p_sumber) returning id into v_id;
  insert into public.order_items(order_id, menu_id, menu_nama, harga, qty)
  select v_id, m.id, m.nama, m.harga, i.qty from jsonb_to_recordset(p_items) as i(menu_id int, qty int) join public.menus m on m.id = i.menu_id;
  insert into public.order_notes(order_id, catatan) select v_id, trim(n) from unnest(coalesce(p_notes, '{}')) n where trim(n) <> '';
  return v_id;
end $function$;


create or replace function public.operational_calendar(p_from date, p_to date)
returns table(tgl date, porsi bigint) language plpgsql stable security definer set search_path = public as $$
begin
  if public.my_role() is distinct from 'Admin' then raise exception 'Akses ditolak.' using errcode = '42501'; end if;
  if p_to - p_from > 92 then raise exception 'Rentang maksimal 92 hari.'; end if;
  return query select * from public._operational_capacity(p_from, p_to);
end $$;

create or replace function public.buyer_availability(p_from date, p_to date)
returns table(tgl date, sisa integer) language plpgsql stable security definer set search_path = public as $$
declare
  capacity int := coalesce((select value::int from app_settings where key = 'kapasitas_harian'), 500);
begin
  if coalesce(public.my_role()::text, '') not in ('Buyer', 'Admin') then raise exception 'Akses ditolak.' using errcode = '42501'; end if;
  if p_to - p_from > 92 then raise exception 'Rentang maksimal 92 hari.'; end if;
  return query select c.tgl, greatest(capacity - c.porsi, 0)::int from public._operational_capacity(p_from, p_to) c;
end $$;

alter table public.orders add column if not exists buyer_request_id uuid;
create unique index if not exists orders_buyer_request_unique on public.orders(buyer_id, buyer_request_id)
  where buyer_request_id is not null;

create or replace function public.buyer_create_order_once(p_request_id uuid, p_nama text, p_wa text, p_tgl date,
  p_jam time, p_alamat text, p_items jsonb, p_notes text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  buyer uuid := auth.uid();
  receipt jsonb;
  order_id uuid;
begin
  if buyer is null or public.my_role() is distinct from 'Buyer' then raise exception 'Akses ditolak.' using errcode = '42501'; end if;
  if p_request_id is null then raise exception 'Nomor permintaan wajib diisi.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(buyer::text || ':' || p_request_id::text, 0));
  select jsonb_build_object('kode', o.kode, 'total', o.total, 'tgl', o.tgl) into receipt from public.orders o
    where o.buyer_id = buyer and o.buyer_request_id = p_request_id;
  if found then return receipt; end if;

  order_id := public._place_order(buyer, 'aplikasi', p_nama, p_wa, p_tgl, p_jam, p_alamat, p_items, p_notes);
  update public.orders o set buyer_request_id = p_request_id where o.id = order_id and o.buyer_id = buyer
    returning jsonb_build_object('kode', o.kode, 'total', o.total, 'tgl', o.tgl) into strict receipt;
  return receipt;
end $$;
revoke all on function public.buyer_create_order_once(uuid,text,text,date,time,text,jsonb,text[]) from public, anon;
grant execute on function public.buyer_create_order_once(uuid,text,text,date,time,text,jsonb,text[]) to authenticated;
revoke all on function public.operational_calendar(date,date) from public, anon;
grant execute on function public.operational_calendar(date,date) to authenticated;

create table if not exists public.wa_proof_links (
  order_id uuid primary key references public.orders(id) on delete cascade,
  token uuid not null unique default gen_random_uuid(),
  expires_at timestamptz not null
);
alter table public.wa_proof_links enable row level security;
revoke all on public.wa_proof_links from public, anon, authenticated;

create or replace function public.wa_place_order(p_wa text, p_nama text, p_alamat text, p_tgl date,
  p_jam time, p_items jsonb, p_notes text[] default '{}'::text[])
returns uuid language plpgsql security definer set search_path = public as $$
declare
  placed uuid;
begin
  placed := public._place_order(null, 'whatsapp', p_nama, public.norm_wa(p_wa), p_tgl, p_jam, p_alamat, p_items, p_notes);
  if not exists (select 1 from wa_outbox where order_id = placed and norm_wa(to_number) = norm_wa(p_wa)) then
    insert into wa_outbox(order_id, to_number, body)
    select id, wa, 'Bukti transfer untuk pesanan ' || kode || '.' from orders where id = placed;
  end if;
  return placed;
end $$;
revoke all on function public.wa_place_order(text,text,text,date,time,jsonb,text[]) from public, anon, authenticated;
grant execute on function public.wa_place_order(text,text,text,date,time,jsonb,text[]) to service_role;

-- Called when dispatching an invoice/reminder, so tokens stay out of outbox logs.
create or replace function public.wa_proof_invite(p_order uuid, p_wa text)
returns uuid language plpgsql security definer set search_path = public as $$
declare link uuid;
begin
  if not exists (select 1 from orders where id = p_order and sumber = 'whatsapp' and is_simulated is not true
    and status = 'Menunggu Pembayaran' and bukti_url is null and norm_wa(wa) = norm_wa(p_wa)) then return null; end if;
  insert into wa_proof_links as l (order_id, expires_at) values (p_order, now() + interval '7 days')
    on conflict (order_id) do update set
      token = case when l.expires_at <= now() then gen_random_uuid() else l.token end,
      expires_at = now() + interval '7 days'
    returning token into link;
  return link;
end $$;

-- A valid link reveals only the receipt information needed on the upload screen.
create or replace function public.wa_proof_receipt(p_token uuid)
returns table(id uuid, kode text, total bigint, received boolean, awaiting boolean)
language sql stable security definer set search_path = public as $$
  select o.id, o.kode::text, o.total::bigint, o.bukti_url is not null, o.status = 'Menunggu Pembayaran'
  from wa_proof_links l join orders o on o.id = l.order_id
  where l.token = p_token and l.expires_at > now() and o.sumber = 'whatsapp' and o.is_simulated is not true
$$;

create or replace function public.wa_attach_proof(p_token uuid, p_path text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  update orders o set bukti_url = p_path, updated_at = now()
  from wa_proof_links l where l.order_id = o.id and l.token = p_token and l.expires_at > now()
    and o.sumber = 'whatsapp' and o.is_simulated is not true and o.status = 'Menunggu Pembayaran'
    and o.bukti_url is null and p_path like 'whatsapp/' || o.id::text || '/%';
  return found;
end $$;

revoke all on function public.wa_proof_invite(uuid,text), public.wa_proof_receipt(uuid), public.wa_attach_proof(uuid,text) from public, anon, authenticated;
grant execute on function public.wa_proof_invite(uuid,text), public.wa_proof_receipt(uuid), public.wa_attach_proof(uuid,text) to service_role;

create or replace function public.process_payment_reminders()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_batas int     := coalesce((select value::int from app_settings where key = 'batas_bayar_hari'), 5);
  v_ingat boolean := coalesce((select value::boolean from app_settings where key = 'ingatkan_bayar'), true);
  v_auto  boolean := coalesce((select value::boolean from app_settings where key = 'auto_batal_belum_lunas'), false);
  v_today date    := public.today_wib();
  v_start timestamptz := (v_today::timestamp at time zone 'Asia/Jakarta');
  r record;
  v_d int;
begin
  for r in
    select id, kode, nama, wa, tgl, total, sumber
    from orders
    where status = 'Menunggu Pembayaran'
      and bukti_url is null
      and is_simulated = false
  loop
    v_d := r.tgl - v_today;

    -- 1) Pengingat 2 dan 1 hari sebelum batas bayar, sekali per hari per pesanan
    if v_ingat and v_d in (v_batas + 1, v_batas + 2) then
      if not exists (
        select 1 from wa_outbox
        where order_id = r.id
          and body like '%pengingat pembayaran%'
          and created_at >= v_start
      ) then
        insert into wa_outbox (order_id, to_number, body)
        values (
          r.id,
          r.wa,
          'Halo ' || r.nama || ', ini pengingat pembayaran pesanan ' || r.kode ||
            ' sebesar Rp' || to_char(r.total, 'FM999G999G999') ||
            '. Batas pembayaran H-' || v_batas || ' (' || to_char(r.tgl - v_batas, 'DD Mon YYYY') ||
            '). ' || case when r.sumber = 'whatsapp' then 'Mohon transfer dan unggah bukti melalui tautan pesanan ini.' else 'Mohon transfer dan unggah bukti bayar di aplikasi Santap.' end
        );
      end if;
    end if;

    -- 2) Auto-batal jika diaktifkan dan sudah lewat batas bayar.
    --    Riwayat proses + WA pemberitahuan dibuat otomatis oleh order_status_trg.
    if v_auto and v_d < v_batas then
      update orders set status = 'Dibatalkan', updated_at = now()
      where id = r.id and status = 'Menunggu Pembayaran' and bukti_url is null;
    end if;
  end loop;
end $$;

commit;
