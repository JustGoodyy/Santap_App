-- =====================================================================
-- 001_app_settings.sql — Task 1: aturan bisnis configurable
-- Jalankan di Supabase SQL Editor (role postgres). Idempotent (aman diulang).
-- Prasyarat: tabel public.app_settings(key, value) dan public.profiles(id, role) sudah ada.
-- =====================================================================

-- 1) Pastikan key unik (dibutuhkan fitur upsert dari layar Pengaturan admin)
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'app_settings_key_unique') then
    alter table public.app_settings add constraint app_settings_key_unique unique (key);
  end if;
end $$;

-- 2) Seed kunci aturan baru (tidak menimpa nilai yang sudah ada)
insert into public.app_settings (key, value) values
  ('kapasitas_harian',      '500'),
  ('min_porsi',             '50'),
  ('lead_time_hari',        '7'),
  ('batas_batal_hari',      '4'),
  ('jam_antar_mulai',       '6'),
  ('jam_antar_selesai',     '18'),
  ('batas_bayar_hari',      '5'),
  ('ingatkan_bayar',        'true'),
  ('auto_batal_belum_lunas','false')
on conflict (key) do nothing;

-- 3) RLS: semua pengguna terautentikasi boleh membaca (buyer butuh info bank & aturan),
--    hanya Admin yang boleh menulis.
alter table public.app_settings enable row level security;

drop policy if exists app_settings_read on public.app_settings;
create policy app_settings_read on public.app_settings
  for select to authenticated
  using (true);

drop policy if exists app_settings_admin_insert on public.app_settings;
create policy app_settings_admin_insert on public.app_settings
  for insert to authenticated
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'Admin'));

drop policy if exists app_settings_admin_update on public.app_settings;
create policy app_settings_admin_update on public.app_settings
  for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'Admin'))
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'Admin'));

-- Catatan: subquery profiles di atas tunduk pada RLS profiles;
-- pastikan ada policy yang mengizinkan user membaca baris profiles miliknya sendiri
-- (aplikasi sudah mengandalkan ini untuk memuat role saat login).
