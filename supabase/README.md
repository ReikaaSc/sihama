# Menyiapkan Supabase SIHAMA

## Menerapkan ke proyek SIHAMA yang sudah dipakai

1. Buat backup database dan, jika memungkinkan, uji dahulu pada staging.
2. Deploy Edge Function `delete-account` seperti langkah di bagian **Email dan siklus akun** di bawah. Function ini menggunakan Storage API sebelum menghapus pengguna, agar file benar-benar terhapus dari bucket.
3. Di Supabase Dashboard, buka **SQL Editor → New query**, tempel seluruh isi `schema.sql`, lalu jalankan. Skrip ini memperbarui schema SIHAMA dan menghapus RPC lama yang menghapus metadata Storage lewat SQL.
4. Jalankan `seed.sql` hanya jika database belum memiliki data referensi diagnosis/gejala dan produk contoh. Jangan seed ulang database produksi tanpa meninjau dampak datanya.
5. Buat akun pelapor melalui aplikasi. Jika konfirmasi email aktif, konfirmasi email sebelum masuk.
6. Buat akun penyuluh dan minimal dua akun mitra toko melalui **Authentication → Users → Add user**. Salin UUID pengguna, lalu jalankan perintah yang sesuai di SQL Editor:

   ```sql
   update public.farmer_profiles
   set access_role = 'penyuluh'
   where user_id = 'UUID-PENGGUNA';
   ```

   Gunakan `mitra_toko` untuk akun mitra. Akun tidak dapat menaikkan perannya sendiri dari aplikasi.
7. Pastikan setiap produk awal memiliki `created_by` yang menunjuk ke UUID akun toko pemiliknya. Produk seed tanpa pemilik tetap terlihat di katalog, tetapi tidak dapat dikelola atau dipesan sampai ditetapkan ke toko.
8. Jalankan aplikasi Android. Perubahan data memerlukan koneksi internet.

Schema ini ditujukan untuk database SIHAMA yang struktur dasarnya sudah dibuat sebelumnya atau database SIHAMA kosong. Jangan jalankan pada database aplikasi lain. Pemeriksaan langsung terhadap proyek Supabase tetap diperlukan; SQL Editor tidak tersedia dari sesi ini.

### Memeriksa RLS dan Storage

- Buka **Database → Tables**, pilih tabel seperti `reports`, `products`, atau `market_orders`, lalu pastikan **RLS enabled** dan kebijakan tampil pada bagian **Policies**. RLS membatasi baris yang dapat dibaca/diubah berdasarkan UID dan peran akun.
- Buka **Storage → Buckets → sihama-media**. Bucket dibuat privat; kebijakan Storage pada `storage.objects` mengatur siapa yang dapat mengunggah, membaca, mengganti, dan menghapus file. Batasnya 5 MB per file dan MIME JPEG/PNG.
- Jangan menguji akses memakai SQL Editor atau `service_role` sebagai bukti RLS: jalankan aplikasi dengan sesi login akun berbeda. Uji minimal dua pelapor dan dua toko, lalu pastikan akun lain tidak bisa membaca laporan, pesanan, bukti transfer, atau mengubah produk yang bukan miliknya.
- Jangan membuat bucket publik atau menambahkan kebijakan `allow all`. Aplikasi memakai unduhan Storage terautentikasi; kunci `service_role` dan password database tidak boleh dimasukkan ke aplikasi.

## Email dan siklus akun

### Konfigurasi Supabase Auth

1. Pada **Authentication → Sign In / Providers → Email**, aktifkan Email provider dan **Confirm email**.
2. Pada **Authentication → URL Configuration**, set **Site URL** ke alamat situs SIHAMA yang benar-benar Anda miliki. Tambahkan `sihama://auth-callback` ke **Redirect URLs**. Aplikasi Android membuka callback ini untuk konfirmasi email dan pemulihan kata sandi.
3. Pada **Authentication → SMTP Settings**, aktifkan SMTP khusus untuk penggunaan publik. Isi host, port TLS, user, password, alamat pengirim, dan nama pengirim dari provider email Anda. Verifikasi domain pengirim (SPF/DKIM) pada provider. Jangan menaruh kredensial SMTP di source code/chat.
4. Pada **Authentication → Email Templates**, pastikan template **Confirm signup** dan **Reset password** memakai `{{ .ConfirmationURL }}`. Aplikasi mengirim redirect `sihama://auth-callback`.
5. Biarkan verifikasi JWT Edge Function aktif. `SUPABASE_SERVICE_ROLE_KEY` hanya digunakan di lingkungan Edge Function Supabase dan tidak boleh dimasukkan ke aplikasi atau repository.

SMTP bawaan Supabase hanya untuk uji terbatas; untuk email ke pengguna umum, sambungkan provider SMTP khusus.

### Contoh provider: Resend

Jika belum memiliki provider, Resend dapat dipakai setelah Anda membuat akun dan memverifikasi domain pengirim yang Anda miliki. Tambahkan subdomain khusus email (misalnya `mail.domain-anda.id`) di Resend, lalu salin record DNS SPF/DKIM yang diberikan Resend ke pengelola DNS domain. Jangan gunakan alamat `gmail.com` atau domain yang tidak Anda kelola sebagai alamat pengirim.

Nilai SMTP Resend untuk dimasukkan di Supabase:

| Kolom | Nilai |
|---|---|
| Host | `smtp.resend.com` |
| Port | `465` (SSL/TLS) atau `587` (STARTTLS) |
| Username | `resend` |
| Password | API key Resend — masukkan langsung di Dashboard, jangan dibagikan |
| Sender email | Alamat pada domain yang sudah diverifikasi, misalnya `no-reply@mail.domain-anda.id` |

Setelah DNS domain terverifikasi, simpan pengaturan SMTP lalu kirim email uji dari Supabase. Pengaturan DNS dapat memerlukan waktu untuk tersebar.

### Deploy penghapusan akun

Dari root repository, gunakan Supabase CLI yang sudah login dan terhubung ke project:

```powershell
supabase login
supabase link --project-ref <PROJECT_REF>
supabase functions deploy delete-account
```

Function `supabase/functions/delete-account/index.ts` memverifikasi JWT pengguna, menghapus file miliknya melalui Storage API, menghapus produknya, lalu menghapus akun Auth agar relasi data terkait mengikuti aturan foreign key. Hapus RPC lama hanya setelah Edge Function berhasil dideploy; `schema.sql` melakukan penghapusan tersebut. Jika proses terhenti, function mengembalikan error dan akun tidak dihapus sebelum upaya pembersihan file/produk selesai.

### Uji di staging

Gunakan alamat email yang bisa Anda akses dan data uji, bukan akun produksi:

1. Daftar dengan email baru. Pastikan email konfirmasi diterima, akun belum dapat masuk sebelum konfirmasi, lalu link kembali membuka SIHAMA dan akun dapat masuk.
2. Uji kata sandi salah, kata sandi benar, keluar, lalu masuk kembali.
3. Pilih **Lupa kata sandi?**. Buka link pemulihan dari email, buat kata sandi baru, pastikan kata sandi baru berhasil masuk dan kata sandi lama ditolak.
4. Buat data uji beserta foto laporan, bukti transfer, dan foto produk. Jalankan penghapusan akun melalui dua konfirmasi, kata sandi, dan jeda lima detik.
5. Pastikan akun sudah tidak ada di **Authentication → Users**, profil/laporan/notifikasi milik akun sudah terhapus, produk toko tersebut sudah terhapus, serta file di bucket sudah hilang. Pesanan pelanggan ikut terhapus; pesanan yang terkait ke toko yang dihapus dapat tetap tersimpan untuk pelanggan dengan `seller_id` kosong.
6. Ulangi dengan akun Pelapor, Penyuluh, dan Mitra Toko. Jangan uji penghapusan langsung pada database produksi.

## Verifikasi akses (wajib di staging)

Jalankan pengujian dengan dua akun untuk setiap peran; jangan memakai akun service role dari aplikasi.

| Data/aksi | Pelapor pemilik | Pelapor lain | Penyuluh | Toko pemilik | Toko lain |
|---|---:|---:|---:|---:|---:|
| Membaca laporan | Ya | Tidak | Ya | Tidak | Tidak |
| Membuat/mengubah laporan sendiri | Ya | Tidak | — | — | — |
| Membaca diagnosis | Ya | Ya | Ya | Ya | Ya |
| Mengelola diagnosis | Tidak | Tidak | Ya | Tidak | Tidak |
| Membaca katalog dan foto produk | Ya | Ya | Ya | Ya | Ya |
| Mengubah produk/foto toko lain | Tidak | Tidak | Tidak | Tidak | Tidak |
| Membaca profil toko publik | Nama toko saja | Nama toko saja | Nama toko saja | Nama toko saja | Nama toko saja |
| Membaca nomor legalitas toko lain | Tidak | Tidak | Tidak | Tidak | Tidak |
| Membaca pesanan | Pelanggan sendiri | Tidak | Tidak | Toko terkait | Tidak |
| Membaca bukti transfer | Pelanggan sendiri | Tidak | Tidak | Toko terkait | Tidak |
| Mengubah status pesanan | Tidak | Tidak | Tidak | Pesanan toko sendiri | Tidak |
| Membaca notifikasi pesanan | Pesanan sendiri | Tidak | Tidak | Pesanan toko sendiri | Tidak |

Selain tabel ini, coba ubah `owner_id`, `created_by`, `seller_id`, dan `access_role`
di request langsung (bukan hanya melalui UI). Pastikan request lintas akun
ditolak. Uji unggah, unduh, ganti, dan hapus foto di bucket `sihama-media`
dengan akun pemilik dan non-pemilik, termasuk memastikan file lebih dari 5 MB
atau MIME selain JPEG/PNG ditolak. Nama toko publik dibaca dari
`public_shop_profiles`; tabel `shop_profiles` hanya boleh dibaca oleh pemilik.

Pembaruan schema hanya dapat menautkan pesanan lama ke toko jika semua item pesanan
memiliki produk dengan pemilik yang sama. Pesanan lama tanpa pemilik yang dapat
ditentukan tetap dapat dilihat pelanggan, tetapi tidak akan muncul pada akun
toko sampai admin menetapkan `seller_id` setelah memverifikasi pemiliknya.

`main.dart` menginisialisasi Supabase dengan URL dan publishable key. Publishable key memang berada di aplikasi klien; kebijakan RLS pada `schema.sql` membatasi akses. Jangan pernah memasukkan `service_role` key atau password database ke aplikasi.

Data lokal yang sudah tersimpan di SQLite tidak otomatis berpindah ke Supabase. Seed hanya berisi referensi diagnosis dan produk awal; laporan dan pesanan demo tidak disalin. Pesanan lama tanpa laporan terkait tetap memiliki `report_id` kosong; pesanan baru melalui aplikasi harus memilih laporan berstatus **Selesai Ditinjau**.
