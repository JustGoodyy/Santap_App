-- =====================================================================
-- 002_payment_reminders.sql — Task 3: pengingat bayar + auto-batal opsional
-- Jalankan di Supabase SQL Editor (role postgres), SETELAH 001_app_settings.sql.
-- Idempotent (aman diulang).
--
-- Perilaku (dikendalikan dari layar Pengaturan admin):
--   * batas_bayar_hari (default 5): pembayaran harus lunas paling lambat H-5.
--   * ingatkan_bayar (default true): WA pengingat ke pembeli pada H-(batas+2)
--     dan H-(batas+1), maksimal 1x per hari per pesanan (dedup via order_id).
--   * auto_batal_belum_lunas (default false): jika true, pesanan belum lunas
--     yang LEWAT batas bayar dibatalkan otomatis.
--   * Pesanan yang sudah unggah bukti bayar (bukti_url terisi) dilewati —
--     menunggu verifikasi admin.
--
-- Sudah diverifikasi dari audit:
--   * wa_outbox.status default 'pending'; trigger wa_dispatch_trg (AFTER INSERT)
--     mengirim otomatis -> insert di sini langsung terkirim.
--   * orders punya trigger order_status_trg (AFTER UPDATE) yang otomatis
--     mencatat order_events + mengirim WA saat status berubah -> auto-batal
--     cukup UPDATE status, tanpa insert manual (mencegah duplikat).
--   * order_events.by_user nullable; orders.bukti_url ada.
-- =====================================================================

create extension if not exists pg_cron;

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
    select id, kode, nama, wa, tgl, total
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
            '). Mohon segera transfer dan unggah bukti bayar di aplikasi Santap agar pesanan diproses. Terima kasih.'
        );
      end if;
    end if;

    -- 2) Auto-batal jika diaktifkan dan sudah lewat batas bayar.
    --    Riwayat proses + WA pemberitahuan dibuat otomatis oleh order_status_trg.
    if v_auto and v_d < v_batas then
      update orders set status = 'Dibatalkan', updated_at = now()
      where id = r.id and status = 'Menunggu Pembayaran';
    end if;
  end loop;
end $$;

-- Jadwalkan tiap hari 08:00 WIB (01:00 UTC). Ganti jadwal lama bila sudah ada.
do $$
begin
  if exists (select 1 from cron.job where jobname = 'santap-payment-reminders') then
    perform cron.unschedule('santap-payment-reminders');
  end if;
  perform cron.schedule('santap-payment-reminders', '0 1 * * *', 'select public.process_payment_reminders()');
end $$;

-- Uji manual sekali (opsional; benar-benar mengirim WA via trigger):
-- select public.process_payment_reminders();
-- select id, order_id, status, left(body, 80) as body, created_at from public.wa_outbox order by id desc limit 10;
