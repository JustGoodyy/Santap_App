# Santap

Santap adalah aplikasi katering untuk pelanggan, pemilik usaha, staf dapur, dan kurir. Pelanggan sering harus menunggu balasan admin untuk mengetahui apakah toko sanggup memenuhi jumlah porsi pada tanggal acara. Di sisi toko, rincian yang tersebar di chat menyulitkan dapur menghitung porsi tiap menu dan kurir memastikan pesanan sampai ke penerima yang tepat. Santap menghubungkan pemesanan, kapasitas harian, rekap produksi, dan pengantaran melalui satu kode pesanan yang bisa dipantau dari HP maupun web.

**SIRKEL-35** · Raja Augustav Noer · NIM 25523008  
[Buka Santap Web](https://santap-hosting.vercel.app/) · [Unduh APK Android ARM64](https://santap-hosting.vercel.app/santap-android.apk)

## Cara menggunakan Santap

1. **Pemilik menyiapkan toko.** Pilih **Daftar → Pemilik katering**, lengkapi identitas dan data usaha, lalu konfirmasi email. Di dalam toko, tambahkan menu dan harga, atur kapasitas harian, minimum porsi, aturan waktu pemesanan, serta rekening pembayaran. Buat akun dapur dan kurir di **Pengaturan → Staf toko**.
2. **Pelanggan memilih toko dan tanggal.** Masuk dari HP atau pilih **Masuk untuk memesan** di web. Akun Google baru masuk sebagai pelanggan. Pilih toko, lihat menu dan sisa kapasitas untuk tanggal acara. Untuk akun Google, selesaikan **Akun → Verifikasi email** sebelum memesan.
3. **Pelanggan membuat pesanan.** Isi menu, porsi, tanggal, jam, alamat pengantaran, nomor WhatsApp, dan catatan khusus. Setelah pesanan tersimpan, lihat kode pesanan serta instruksi pembayaran dan unggah bukti transfer melalui detail pesanan.
4. **Admin memeriksa pembayaran di web.** Klik **Login akun toko**, masuk sebagai admin, lalu buka **Pesanan**. Cocokkan kode pesanan dan bukti dengan pembayaran yang diterima. Pilih **Konfirmasi Lunas** setelah pembayaran diperiksa.
5. **Dapur menyiapkan pesanan.** Staf masuk menggunakan ID dari admin. Lihat rekap produksi pada tanggal acara untuk mengetahui jumlah porsi setiap menu, lalu perbarui progres produksi sesuai pekerjaan di dapur.
6. **Kurir menyelesaikan pengantaran.** Masuk sebagai kurir, buka pesanan yang siap diantar, periksa tujuan dan penerima, lalu perbarui status saat pesanan dikirim dan diterima. Pelanggan bisa mengikuti pesanan yang sama melalui **Riwayat**.

## Login Google dan verifikasi pemesan

Akun Google baru mendapat peran pelanggan. Pelanggan dapat memilih toko sebelum verifikasi. Buka **Akun → Verifikasi email**, kirim kode, lalu masukkan kode dari email. Verifikasi berlaku di semua toko untuk alamat tersebut.

Untuk proyek online, buat OAuth client bertipe **Web application** di Google Cloud dan daftarkan `https://cwmhxczwszabechbqfyl.supabase.co/auth/v1/callback` sebagai **Authorized redirect URI**. Pasang Client ID dan Client Secret di provider Google pada Supabase Auth. Untuk pengiriman kode ke pelanggan, sambungkan SMTP di Supabase lalu terapkan template **Magic Link** dari `supabase/templates/magic_link.html`. Panjang kode mengikuti konfigurasi Auth.

Untuk menguji lewat Chrome, jalankan proyek di folder `santap_web`. Daftar redirect untuk aplikasi web, seluler, dan desktop tercantum di `supabase/config.toml`.

## Menjalankan Santap

Pasang Flutter SDK. Untuk Android, sambungkan HP dengan USB debugging aktif atau jalankan emulator. Dari folder utama repositori:

```powershell
flutter pub get
flutter devices
flutter run -d ID_PERANGKAT
```

Ganti `ID_PERANGKAT` dengan ID Android yang tampil. Untuk web, jalankan dari terminal lain di folder utama:

```powershell
cd santap_web
flutter pub get
flutter run -d chrome --web-port=7357
```

Kedua aplikasi menggunakan proyek Supabase online yang sama. Login dan pemuatan data toko memerlukan internet. Docker Desktop boleh ditutup.

Peluncur **Buka Santap Uji.cmd** memakai database demo terpisah di komputer dan memerlukan Docker. Di halaman masuknya tertulis **Versi uji lokal**.

## Toko pribadi, rekap produksi, dan revisi

Di **Pengaturan → Staf toko**, admin bisa mendaftarkan akun dapur atau kurir dengan nama, username, dan password. Staf masuk memakai ID yang tampil di daftar (misalnya `dapur-melati/rina`) dan password dari admin. Username yang sama boleh dipakai oleh toko berbeda. Untuk memasang fitur ini pada proyek Supabase lain, terapkan migrasi `managed_shop_staff` dan deploy Edge Function `shop-staff`.

Saat pelanggan masuk dari halaman utama, pilih toko katering untuk membuka katalog dan ketentuan pemesanannya. Ikon **Ganti toko** di bagian atas katalog membuka daftar toko kembali. Tautan pemesanan yang dibagikan pemilik langsung membuka toko tujuan setelah login. Pemilik, staf dapur, dan kurir masuk ke toko tempat mereka bertugas.

Gunakan database Santap yang sudah ada. Migrasi pertama menempatkan menu, pesanan, pengaturan, serta log WhatsApp lama di toko awal `santap`. Akun pelanggan dan nomor pesanan tetap sama. Admin, staf produksi, dan kurir yang aktif tetap menjadi anggota toko awal.

1. Sesudah migrasi `006_checkout_and_proof.sql`, terapkan `shop_workspaces`, `confirmed_kitchen_recap`, `store_access`, `order_revisions`, lalu `shop_request_identity` menurut urutan nama berkas di `supabase/migrations`. Uji `supabase/tests/shop_orders.sql` pada database uji dengan skema Santap. Pengujian memakai pesanan dan akun contoh.
2. Rilis fungsi `admin-users` yang membatasi pengelolaan akun internal sebelum membuka pendaftaran toko. Rilis `wa-inbound` yang mengenali toko bersama migrasi, kemudian publikasikan build Flutter. Versi lama webhook membaca katalog global sehingga perlu diganti sebelum toko kedua mulai menerima pesanan.
3. Terapkan `owner_registration` sesudah migrasi toko. Di halaman **Daftar**, pelanggan bisa membuat akun untuk memesan. Pemilik memilih **Pemilik katering**, mengisi nama pemilik, nama usaha, email, WhatsApp usaha dan password. Setelah email terkonfirmasi, pemilik mendapat toko dan tautan sendiri. Akun yang sudah ada juga dapat membuka usaha dari ikon toko. Pemilik mengisi rekening dan kuota melalui **Pengaturan**, menambahkan menu, dan membagikan tautan toko. **Staf toko → Undang staf lewat kode** menghasilkan kode sekali pakai bagi staf yang sudah memiliki akun pribadi. Untuk tautan dari aplikasi mobile, bangun dengan `--dart-define=SANTAP_WEB_URL=https://alamat-web-santap` sesuai alamat publik yang dipakai.
4. Kirim `MENU` atau `BANTUAN` langsung ke nomor WhatsApp toko. Perangkat yang menerima pesan menentukan toko tujuan.
5. Pelanggan mengajukan perubahan lewat **Riwayat → Revisi pesanan**. Pemilik menyetujui atau menolak dari pesanan tersebut. Jika pesanan sudah lunas dan harganya berubah, pemilik menyelesaikan selisih pembayaran dengan pelanggan sebelum menyetujui. Rekap dapur menampilkan jumlah final setelah persetujuan. Tenggat bawaan revisi adalah H-2 dan bisa diubah per toko.

## Rilis pemesanan dan bukti WhatsApp

### WhatsApp pribadi per toko

Terapkan migrasi `shop_whatsapp_config` setelah `shop_request_identity`. Rilis fungsi `wa-connect`, `wa-inbound`, dan `send-wa` bersama pengaturan `verify_jwt` di `supabase/config.toml`. Ketiganya memeriksa sendiri sesi admin, kunci webhook perangkat, atau tiket sekali pakai dari database. Jalankan pengujian `supabase/tests/shop_whatsapp.sql` hanya pada database uji yang memiliki Supabase Vault.

Untuk mengaktifkan pengiriman otomatis sejak rilis, isi alamat worker dari SQL Editor pada proyek tujuan. Nomor pertama yang diverifikasi juga mendaftarkan alamat worker secara otomatis. Untuk instalasi self-hosted, `WA_DISPATCH_URL` dapat menunjuk alamat fungsi yang dapat dijangkau PostgreSQL.

```sql
insert into santap_private.wa_dispatch_config(id,endpoint)
values(true,'https://<project-ref>.supabase.co/functions/v1/send-wa')
on conflict(id) do update set endpoint=excluded.endpoint;
```

Pemilik membuka **WhatsApp → WhatsApp toko**, mengisi nomor perangkat dan token perangkat yang sudah terhubung di Fonnte, lalu memilih **Verifikasi dan simpan**. Untuk menerima pesanan lewat chat, salin webhook toko ke kolom webhook perangkat di dashboard Fonnte. Webhook memerlukan HTTPS publik. Token disimpan di Vault. Setelah pergantian nomor, antrean yang dibuat sebelum pergantian tidak dikirim dari perangkat baru.

Konfigurasi lama `FONNTE_TOKEN` dan kunci webhook bersama hanya melayani toko awal Santap sampai admin menghubungkan perangkat sendiri. Toko lain perlu menyambungkan perangkat masing-masing. Tombol **Putuskan perangkat** menghentikan penggunaan nomor tersebut dan menonaktifkan webhook-nya.

### Tautan bukti transfer

1. Pada database Santap yang sudah menggunakan migrasi 001–005, jalankan
   `supabase/migrations/006_checkout_and_proof.sql`. Migrasi mempertahankan
   pesanan lama dan menambahkan penyimpanan nomor permintaan serta tautan bukti.
2. Dari folder `santap_web`, bangun web dengan `flutter build web --release` dan publikasikan isi
   `build/web` di alamat HTTPS Santap. Tetapkan secret Edge Functions
   `SANTAP_WEB_URL` ke URL halaman utama tersebut, termasuk subdirektori jika ada.
3. Deploy fungsi `wa-proof`, `send-wa`, dan `wa-inbound` dari proyek ini.
   Konfigurasi `supabase/config.toml` mengizinkan pelanggan membuka `wa-proof`
   tanpa login. Fungsi memeriksa token pribadi dan status pesanan sebelum mengaitkan
   foto ke bucket privat `bukti-bayar` yang juga dipakai aplikasi.
4. Distribusikan build mobile baru. Di lingkungan uji, buat pesanan WhatsApp,
   buka tautan dari tagihannya, unggah foto, dan periksa bukti dari akun admin.
   Kirim `BUKTI <kode pesanan>` dari nomor pemesan untuk meminta tautan kembali.

