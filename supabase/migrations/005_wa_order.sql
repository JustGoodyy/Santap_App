-- =====================================================================
-- 005_wa_order.sql — Task 4: alur pemesanan via WhatsApp (versi selaras)
-- Jalankan di Supabase SQL Editor (role postgres) proyek Katering.
-- Idempotent (aman diulang). Menyelaraskan RPC dengan edge function
-- wa-inbound yang sudah ada (format PESAN multi-baris, multi-menu).
-- =====================================================================

-- Normalisasi nomor WA: buang non-digit, awalan 0 -> 62.
create or replace function public.norm_wa(t text)
returns text
language sql
immutable
as $$
  select case when d like '0%' then '62' || substring(d from 2) else d end
  from (select regexp_replace(coalesce(t, ''), '\D', '', 'g') as d) s;
$$;

-- State percakapan tidak dipakai (bot lama satu pesan lengkap); bersihkan.
drop table if exists public.wa_sessions;

drop function if exists public.wa_place_order(text, text, text, date, time without time zone, jsonb, text[]);
drop function if exists public.wa_cancel_order(text, text);
drop function if exists public.wa_order_status(text, text);

create or replace function public.wa_place_order(p_wa text, p_nama text, p_alamat text, p_tgl date, p_jam time without time zone, p_items jsonb, p_notes text[] default '{}'::text[])
returns uuid
language plpgsql
security definer
set search_path = public
as $$
begin
  return public._place_order(null, 'whatsapp', p_nama, public.norm_wa(p_wa), p_tgl, p_jam, p_alamat, p_items, p_notes);
end $$;

create or replace function public.wa_cancel_order(p_wa text, p_kode text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  o public.orders;
  v_batas int := coalesce((select value::int from app_settings where key = 'batas_batal_hari'), 4);
begin
  select * into o from public.orders
  where kode = p_kode and public.norm_wa(wa) = public.norm_wa(p_wa) and sumber = 'whatsapp'
  for update;
  if not found then raise exception 'Pesanan % tidak ditemukan untuk nomor ini.', p_kode; end if;
  if o.status in ('Selesai', 'Dibatalkan') then raise exception 'Pesanan berstatus "%" tidak dapat dibatalkan.', o.status; end if;
  if (o.tgl - public.today_wib()) < v_batas then raise exception 'Pesanan tidak dapat dibatalkan mulai H-% dari tanggal acara.', v_batas - 1; end if;
  update public.orders set status = 'Dibatalkan', updated_at = now() where id = o.id;
end $$;

create or replace function public.wa_order_status(p_wa text, p_kode text default null)
returns table(kode text, status text, tgl date, jam time without time zone, porsi int, total int)
language sql
stable security definer
set search_path = public
as $$
  select kode, status, tgl, jam, porsi, total
  from public.orders
  where public.norm_wa(wa) = public.norm_wa(p_wa) and (p_kode is null or kode = p_kode)
  order by created_at desc
  limit 5;
$$;

revoke execute on function public.wa_place_order(text, text, text, date, time without time zone, jsonb, text[]) from public, anon, authenticated;
revoke execute on function public.wa_cancel_order(text, text) from public, anon, authenticated;
revoke execute on function public.wa_order_status(text, text) from public, anon, authenticated;
grant execute on function public.wa_place_order(text, text, text, date, time without time zone, jsonb, text[]) to service_role;
grant execute on function public.wa_cancel_order(text, text) to service_role;
grant execute on function public.wa_order_status(text, text) to service_role;
