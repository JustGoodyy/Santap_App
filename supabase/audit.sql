-- =====================================================================
-- audit.sql — Task 2: audit keamanan & integritas data
-- Jalankan SATU PER SATU bagian di Supabase SQL Editor, lalu ekspor/salin
-- hasilnya untuk dianalisis. Script ini READ-ONLY (tidak mengubah apa pun).
-- =====================================================================

-- A. Struktur tabel & kolom (verifikasi skema yang diasumsikan aplikasi)
select table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
order by table_name, ordinal_position;

-- B. Status RLS per tabel (rowsecurity = true berarti RLS aktif)
select tablename, rowsecurity
from pg_tables
where schemaname = 'public'
order by tablename;

-- C. Semua policy RLS (periksa: buyer hanya lihat miliknya, kurir hanya tugasnya,
--    admin penuh, tidak ada policy yang bocor ke anon)
select tablename, policyname, cmd, roles, qual, with_check
from pg_policies
where schemaname = 'public'
order by tablename, policyname;

-- D. Definisi lengkap semua fungsi/RPC (untuk menulis patch validasi server:
--    min porsi, H-7, kapasitas, batas batal, jam antar — harus baca app_settings)
select p.proname as name,
       pg_get_function_identity_arguments(p.oid) as args,
       p.prosecdef as security_definer,
       pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
order by p.proname;

-- E. Trigger di tabel public (mis. trigger status orders / wa_outbox)
select event_object_table, trigger_name, action_timing, event_manipulation, action_statement
from information_schema.triggers
where trigger_schema = 'public'
order by event_object_table, trigger_name;

-- F. Privilege tabel untuk role API (anon tidak boleh punya akses tulis apa pun)
select grantee, table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public' and grantee in ('anon', 'authenticated', 'service_role')
order by table_name, grantee, privilege_type;

-- G. Isi app_settings saat ini
select * from public.app_settings order by key;

-- H. Distribusi role user
select role, count(*) from public.profiles group by role order by role;

-- I. Sampel wa_outbox & order_events (verifikasi kolom/status/default timestamp
--    yang dipakai migration 002_payment_reminders.sql)
select * from public.wa_outbox order by id desc limit 3;
select * from public.order_events order by at desc limit 3;

-- J. Ekstensi terpasang (pg_cron dibutuhkan untuk pengingat bayar otomatis)
select extname, extversion from pg_extension order by extname;

-- K. Job cron yang sudah ada — JALANKAN HANYA JIKA pg_cron sudah terpasang:
-- select jobid, jobname, schedule, command, active from cron.job order by jobid;
