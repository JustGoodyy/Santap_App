-- =====================================================================
-- 004_menu_photos.sql — Foto menu asli (bucket storage + kolom foto_url)
-- Jalankan di Supabase SQL Editor (role postgres), SETELAH 001 & 003.
-- Idempotent (aman diulang).
--
-- Path objek: {menu_id}.jpg (upsert saat ganti foto).
-- Bucket public -> buyer bisa memuat foto tanpa login sekalipun;
-- tulis/hapus hanya Admin (lewat policy di storage.objects).
-- =====================================================================

alter table public.menus add column if not exists foto_url text;

insert into storage.buckets (id, name, public)
values ('menu-photos', 'menu-photos', true)
on conflict (id) do nothing;

drop policy if exists menu_photos_read on storage.objects;
create policy menu_photos_read on storage.objects
  for select to public
  using (bucket_id = 'menu-photos');

drop policy if exists menu_photos_admin_insert on storage.objects;
create policy menu_photos_admin_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'menu-photos' and public.my_role() = 'Admin');

drop policy if exists menu_photos_admin_update on storage.objects;
create policy menu_photos_admin_update on storage.objects
  for update to authenticated
  using (bucket_id = 'menu-photos' and public.my_role() = 'Admin')
  with check (bucket_id = 'menu-photos' and public.my_role() = 'Admin');

drop policy if exists menu_photos_admin_delete on storage.objects;
create policy menu_photos_admin_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'menu-photos' and public.my_role() = 'Admin');
