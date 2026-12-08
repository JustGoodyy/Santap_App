# Laporan Progres Integrasi Santap

**Judul proyek:** Pengembangan Prototipe Aplikasi Katering untuk Pemesanan Paket, Jadwal Produksi, dan Pengantaran Pesanan  
**Nama pembuat:** Raja Augustav Noer  
**NIM:** 25523008  
**Kode SIRKEL:** SIRKEL-35

| Reviewer | Nama |
|---|---|
| 1 | |
| 2 | |
| 3 | |

## Alur penggunaan mobile dan web

Proyek Android dijalankan dari folder utama. Proyek browser dijalankan dari `santap_web` dengan `flutter run -d chrome --web-port=7357`. Keduanya memakai akun, data, dan aturan bisnis yang sama. Pada layar desktop, admin dapat berpindah dari pesanan ke rekap produksi atau analitik melalui navigasi samping.

Pelanggan memilih toko melalui HP, memeriksa menu dan sisa kapasitas pada tanggal acara, lalu membuat pesanan. Admin menggunakan browser untuk memeriksa pesanan dan mengonfirmasinya. Dapur melihat rekap produksi berdasarkan tanggal. Kurir memperbarui status pengantaran dari HP. Pelanggan dapat melihat perubahan status pada riwayat pesanan.

## Progres persyaratan teknis

| Komponen | Penerapan pada Santap | Bukti atau pengujian yang perlu dilengkapi |
|---|---|---|
| Mobile–web | Flutter Android dan Flutter Web memakai sumber data toko yang sama. Web mendukung pekerjaan admin, sedangkan HP dapat digunakan pelanggan dan kurir di lokasi. | Dokumentasikan satu kode pesanan dari pembuatan di HP hingga konfirmasi di web dan penerimaan di HP. |
| Supabase | Supabase menyimpan menu, pesanan, kapasitas, dan keanggotaan staf per toko. Hak akses membedakan pelanggan, admin, dapur, dan kurir. | Bandingkan menu dua toko dan tampilan dua peran dalam demo. |
| Google Login | OAuth Google tersedia pada Android dan web. Akun Google baru mendapat peran pelanggan. Verifikasi email diperlukan sebelum pemesanan. | Alur login dan verifikasi dilaporkan berhasil. Rekam proses pada kedua platform. |
| AI API | Fungsi Supabase memakai Gemini untuk menyusun draf pesanan dari chat WhatsApp. Admin memeriksa menu, porsi, dan instruksi sebelum menyimpan. | Integrasi telah dibuat. Pada pemeriksaan terakhir, API key belum terdaftar. Keberhasilan panggilan Gemini langsung masih perlu dibuktikan dengan chat uji. |
| Machine Learning | Naive Bayes mengklasifikasikan catatan menu menggunakan frekuensi kata pada contoh berlabel. Admin dapat melihat kelas dan probabilitas. Model menggunakan data simulasi. | Tunjukkan masukan catatan, hasil klasifikasi, dan satu contoh kesalahan atau keterbatasan model. |

## Before vs after

Masukan berikut merupakan simulasi untuk menyusun draf laporan. Setelah peer review, isi nama reviewer dan ganti masukan simulasi dengan temuan asli.

| Aspek | Before | Masukan reviewer (simulasi) | After |
|---|---|---|---|
| Pemilihan toko | Pelanggan langsung masuk ke toko awal sesudah login. | “Saya ingin memilih katering sebelum melihat menu karena ketentuan tiap toko berbeda.” | Pelanggan dapat memilih toko, melihat menu dan ketentuannya, serta berpindah toko. |
| Pengelolaan staf | Admin belum memiliki menu khusus untuk mendaftarkan dapur dan kurir tokonya. | “Kalau ada kurir baru, saya ingin bisa membuatkan akun dari toko saya sendiri.” | Admin dapat mendaftarkan akun staf, menentukan peran dapur atau kurir, dan melihat staf tokonya. |
| Pesanan dari WhatsApp | Pemrosesan otomatis mengandalkan format pesan tertentu. Chat bebas perlu ditafsirkan dan disalin oleh admin. | “Kalau pelanggan menulis pesanan dalam satu paragraf, saya ingin mengecek draf tanpa mengetik ulang semua jumlah.” | Fitur draf Gemini disiapkan untuk mengisi formulir dan menampilkan bagian yang perlu diklarifikasi. Admin tetap mengonfirmasi pesanan. Uji langsung menunggu API key. |
