# Menyiapkan Supabase SIHAMA

## Menerapkan ke proyek SIHAMA yang sudah dipakai

1. Buat backup database dan uji seluruh perubahan di staging terlebih dahulu. Migrasi nama tabel/kolom memerlukan pemeliharaan singkat: hentikan sementara aplikasi lama agar tidak mengirim kueri saat nama sedang diubah.
2. Jika database sudah memakai nama tabel/kolom lama berbahasa Inggris, jalankan sekali `migrations/20261203_rename_schema_to_indonesian.sql` melalui **SQL Editor → New query**. Migrasi ini menggunakan `ALTER TABLE ... RENAME`, sehingga data dan relasi yang ada tetap dipertahankan. Jangan jalankan migrasi ini pada database kosong atau untuk kedua kalinya.
3. Segera jalankan seluruh `schema.sql` versi terbaru. Untuk database kosong, lewati migrasi rename dan jalankan langsung `schema.sql`.
4. Jalankan sekali `migrations/20261204_admin_verification.sql` setelah `schema.sql`. Migrasi ini menambahkan peran Admin, pengajuan verifikasi dokumen, pembatasan akun nonaktif/menunggu, notifikasi akun, dan log aktivitas.
5. Untuk database yang sebelumnya sudah menjalankan migrasi admin, jalankan sekali `migrations/20261208_allow_admin_profile_role.sql`. Migrasi ini menghapus constraint label role lama yang menolak nilai tampilan `Admin`; hak akses tetap ditentukan oleh `peran_akses`.
6. Jalankan sekali `migrations/20261205_realtime_publication.sql` setelah skema tersedia. Migrasi ini menambahkan tabel SIHAMA ke publication `supabase_realtime`; bila Realtime gagal tersambung, aplikasi tetap memakai penyegaran 5 detik.
7. Deploy Edge Function `delete-account` seperti langkah di bagian **Email dan siklus akun** di bawah setelah skema baru tersedia. Function ini menggunakan Storage API sebelum menghapus pengguna, agar file benar-benar terhapus dari bucket.
8. Untuk mengaktifkan penghapusan laporan yang tidak diambil penyuluh, ikuti bagian **Penghapusan otomatis laporan** di bawah. Deploy function dan simpan secret Vault sebelum menjalankan migrasi `migrations/20261206_expire_unclaimed_reports.sql`.
9. Jalankan sekali `migrations/20261207_remove_demo_market_products.sql` untuk menghapus empat produk contoh tanpa pemilik yang sebelumnya dipasang melalui `seed.sql`. Produk milik toko dan rincian riwayat pesanan tetap aman.
10. Jalankan `seed.sql` hanya jika database belum memiliki data referensi diagnosis/gejala. Seed tidak lagi menambahkan produk contoh. Jangan seed ulang database produksi tanpa meninjau dampaknya.
11. Buat akun awal melalui aplikasi. Pendaftaran mandiri membuat akun Pelapor. Setelah masuk, pengguna dapat mengajukan verifikasi Penyuluh atau Mitra Toko dari halaman Profil.
12. Buat akun admin awal melalui **Authentication → Users → Add user**, salin UUID pengguna, lalu jalankan satu kali dari SQL Editor dengan hak pemilik proyek:

   ```sql
   update public.profil_petani
   set peran = 'Admin',
       peran_akses = 'admin'
   where pengguna_id = 'UUID-ADMIN';
   ```

   Jangan memberi peran Admin melalui form atau memberi aplikasi klien izin mengubah `peran_akses`. Admin pertama harus dibuat oleh pemilik proyek.
13. Admin dapat meninjau dokumen dan mengaktifkan peran melalui panel. Pengajuan yang menunggu membatasi akses fitur dan menampilkan status kepada pemohon. Akun nonaktif tetap tersimpan, tetapi RLS membatasi akses datanya.
14. Mitra Toko dapat menambahkan produk nyata di **AgriMarket → Tambah produk**. Pelapor dapat memesan produk dengan stok setelah salah satu laporannya berstatus **Selesai Ditinjau**.
15. Bangun dan rilis versi aplikasi terbaru, lalu uji dengan akun Pelapor, Admin, Penyuluh, dan Mitra Toko. Perubahan data memerlukan koneksi internet.

Schema ini ditujukan untuk database SIHAMA yang struktur dasarnya sudah dibuat sebelumnya atau database SIHAMA kosong. Jangan jalankan pada database aplikasi lain. Pemeriksaan langsung terhadap proyek Supabase tetap diperlukan; SQL Editor tidak tersedia dari sesi ini.

Nama tabel dan kolom pada skema aplikasi menggunakan Bahasa Indonesia, misalnya `profil_petani.pengguna_id`, `laporan.pemilik_id`, dan `produk.dibuat_oleh`. Kata kunci PostgreSQL dan skema bawaan Supabase seperti `auth.users` tetap memakai nama aslinya.

Nama fungsi RPC dan helper yang sudah menjadi kontrak aplikasi, seperti `place_market_order` dan `current_access_role`, tetap dipertahankan agar pemanggilan aplikasi dan kebijakan yang ada tidak berubah.

### Memeriksa RLS dan Storage

- Buka **Database → Tables**, pilih tabel seperti `laporan`, `produk`, atau `pesanan`, lalu pastikan **RLS enabled** dan kebijakan tampil pada bagian **Policies**. RLS membatasi baris yang dapat dibaca/diubah berdasarkan UID dan peran akun.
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

### Penghapusan otomatis laporan

Laporan hanya dihapus jika berstatus `Diajukan`, `penyuluh_id` masih kosong, dan sudah berumur lebih dari 7 hari sejak dibuat. Laporan yang sudah ditugaskan kepada penyuluh tidak memenuhi kriteria. Untuk laporan lama yang belum memiliki kolom `dibuat_pada`, hitungan 7 hari dimulai saat `schema.sql` atau migrasi ini pertama kali menambahkan kolom tersebut agar laporan lama tidak langsung terhapus. Pemeriksaan berjalan setiap jam; setelah melewati 7 hari, penghapusan terjadi pada jadwal pemeriksaan berikutnya. Pemilik menerima notifikasi di tab **Notifikasi**.

1. Pastikan migrasi `20261204_admin_verification.sql` sudah diterapkan karena function mengirim notifikasi akun.
2. Buat satu token acak kuat (minimal 32 byte), lalu simpan token yang sama di **Edge Functions → Secrets** dengan nama `CLEANUP_CRON_SECRET` dan di **Database → Vault**. Jangan masukkan nilainya ke source code atau chat.
3. Di **Database → Vault**, buat tiga secret:
   - `sihama_project_url`: URL proyek Supabase, misalnya `https://<project-ref>.supabase.co`.
   - `sihama_cleanup_publishable_key`: publishable key SIHAMA dari pengaturan API proyek.
   - `sihama_cleanup_cron_secret`: token acak yang sama dengan `CLEANUP_CRON_SECRET`.
4. Deploy function:

   ```powershell
   supabase functions deploy cleanup-unclaimed-reports
   ```

   Konfigurasi menonaktifkan verifikasi JWT hanya untuk function ini. Aksesnya tetap dilindungi header rahasia khusus yang diverifikasi function; jangan gunakan header tersebut untuk function lain.
5. Jalankan `migrations/20261206_expire_unclaimed_reports.sql` sekali melalui SQL Editor. Migrasi membuat fungsi klaim terbatas, menghapus foto melalui Storage API sebelum baris laporan, mencatat notifikasi pemilik, dan menjadwalkan pemanggilan Edge Function setiap jam dengan `pg_cron`/`pg_net`. `service_role` hanya tersimpan di lingkungan Edge Function, tidak dikirim lewat antrean `pg_net`.
6. Pastikan jadwal aktif:

   ```sql
   select jobname, schedule, active
   from cron.job
   where jobname = 'sihama-cleanup-unclaimed-reports';
   ```

   Periksa **Logs → Edge Functions** dan log `pg_net` bila pemanggilan gagal. Jika penghapusan foto gagal, baris laporan dipertahankan dan klaim dilepas agar dapat dicoba lagi.
7. Uji hanya di staging: buat laporan uji tanpa penyuluh, ubah `dibuat_pada` menjadi lebih dari 7 hari lalu melalui SQL Editor, tunggu jadwal atau panggil function dari lingkungan tepercaya dengan secret, lalu pastikan baris dan foto terhapus serta notifikasi muncul. Jangan memundurkan waktu laporan produksi untuk pengujian.

### Uji di staging

Gunakan alamat email yang bisa Anda akses dan data uji, bukan akun produksi:

1. Daftar dengan email baru. Pastikan email konfirmasi diterima, akun belum dapat masuk sebelum konfirmasi, lalu link kembali membuka SIHAMA dan akun dapat masuk.
2. Uji kata sandi salah, kata sandi benar, keluar, lalu masuk kembali.
3. Pilih **Lupa kata sandi?**. Buka link pemulihan dari email, buat kata sandi baru, pastikan kata sandi baru berhasil masuk dan kata sandi lama ditolak.
4. Buat data uji beserta foto laporan, bukti transfer, dan foto produk. Jalankan penghapusan akun melalui dua konfirmasi, kata sandi, dan jeda lima detik.
5. Pastikan akun sudah tidak ada di **Authentication → Users**, profil/laporan/notifikasi milik akun sudah terhapus, produk toko tersebut sudah terhapus, serta file di bucket sudah hilang. Pesanan pelanggan ikut terhapus; pesanan yang terkait ke toko yang dihapus dapat tetap tersimpan untuk pelanggan dengan `penjual_id` kosong.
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

Selain tabel ini, coba ubah `pemilik_id`, `dibuat_oleh`, `penjual_id`, dan `peran_akses`
di request langsung (bukan hanya melalui UI). Pastikan request lintas akun
ditolak. Uji unggah, unduh, ganti, dan hapus foto di bucket `sihama-media`
dengan akun pemilik dan non-pemilik, termasuk memastikan file lebih dari 5 MB
atau MIME selain JPEG/PNG ditolak. Nama toko publik dibaca dari
`profil_toko_publik`; tabel `profil_toko` hanya boleh dibaca oleh pemilik.

Pembaruan schema hanya dapat menautkan pesanan lama ke toko jika semua item pesanan
memiliki produk dengan pemilik yang sama. Pesanan lama tanpa pemilik yang dapat
ditentukan tetap dapat dilihat pelanggan, tetapi tidak akan muncul pada akun
toko sampai admin menetapkan `penjual_id` setelah memverifikasi pemiliknya.

`main.dart` menginisialisasi Supabase dengan URL dan publishable key. Publishable key memang berada di aplikasi klien; kebijakan RLS pada `schema.sql` membatasi akses. Jangan pernah memasukkan `service_role` key atau password database ke aplikasi.

Data lokal yang sudah tersimpan di SQLite tidak otomatis berpindah ke Supabase. Seed hanya berisi referensi diagnosis dan produk awal; laporan dan pesanan demo tidak disalin. Pesanan lama tanpa laporan terkait tetap memiliki `laporan_id` kosong; pesanan baru melalui aplikasi harus memilih laporan berstatus **Selesai Ditinjau**.
