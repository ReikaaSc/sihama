# Alur Backend SIHAMA: APK Flutter ke Supabase

Dokumen ini menjelaskan perjalanan data dari aplikasi SIHAMA di Android sampai
ke layanan Supabase dan kembali ke layar. Isinya mengikuti implementasi pada
repository saat ini, sehingga dapat dipakai sebagai naskah dan bahan tanya-jawab
presentasi.

## 1. Gambaran arsitektur

```text
Pengguna
   │ interaksi UI
   ▼
APK Flutter
   ├── Screen / Widget: menerima input, validasi tampilan, menampilkan hasil
   ├── Repository / Auth service: mengubah aksi menjadi operasi backend
   └── Supabase Flutter client
          │ HTTPS / WebSocket dengan JWT sesi pengguna
          ├── Supabase Auth (GoTrue) ── akun, login, sesi, email
          ├── Supabase Data API ─────── PostgreSQL + PostgREST + RLS
          ├── Supabase Storage API ──── bucket privat `sihama-media`
          ├── Supabase Realtime ─────── perubahan tabel yang dipublikasi
          └── Supabase Edge Functions ─ delete-account / cleanup
                                         │ service role hanya di server
                                         └── Auth Admin, Storage, RPC PostgreSQL
```

Backend SIHAMA bukan satu server REST buatan sendiri. APK berkomunikasi langsung
dengan layanan Supabase melalui SDK. Aturan bisnis dan keamanan berada pada
kombinasi PostgreSQL (constraint, RLS, trigger, dan RPC) serta Edge Function
untuk proses yang perlu hak istimewa. Tidak ada proses otomatis sinkronisasi
SQLite ke Supabase: aplikasi yang dijalankan normal menggunakan repositori
online.

| Lapisan | Tanggung jawab |
|---|---|
| Flutter UI | Mengambil input pengguna, menampilkan status/loading/error, dan memanggil aksi fitur. |
| Auth service / repository | Mengemas permintaan Supabase dan memetakan baris database ke model aplikasi. |
| Supabase Auth | Menerbitkan dan memeriksa identitas serta token sesi pengguna. |
| PostgreSQL | Menyimpan data SIHAMA, menjalankan validasi transaksi, trigger, dan RPC. |
| RLS (Row Level Security) | Menentukan baris yang dapat dibaca/ditulis berdasarkan `auth.uid()` dan peran aktif. |
| Storage | Menyimpan foto, bukti transfer, dan dokumen pada bucket privat. |
| Realtime | Mengirim sinyal perubahan tabel untuk menyegarkan data layar. |
| Edge Functions | Menjalankan penghapusan akun dan pembersihan laporan terjadwal dengan kredensial server. |

## 2. Titik masuk kode aplikasi

1. `lib/main.dart` menyiapkan Flutter lalu menjalankan `Supabase.initialize`.
2. `lib/core/config/supabase_config.dart` menyediakan URL proyek dan
   **publishable key** (konfigurasi publik yang memang ada di aplikasi klien).
   Redirect autentikasi aplikasi adalah `sihama://auth-callback`.
3. `SupabaseSecureSessionStorage` menyimpan sesi dan verifier PKCE memakai
   secure storage perangkat. Nilai sesi lama dari `SharedPreferences` dimigrasi
   ke penyimpanan aman lalu salinan lama dihapus.
4. `lib/app.dart` membangun `SupabaseAuthService`,
   `SupabaseSihamaRepository`, dan repositori admin dari `Supabase.instance.client`.
   Jika sesi dipulihkan, aplikasi mengambil profil/status/peran sebelum memilih
   shell yang sesuai. Jika pemulihan gagal, error ditampilkan dan pengguna dapat
   mencoba lagi.
5. Layar mengakses operasi melalui kontrak repository; implementasi daring
   berada di `lib/features/sihama/data/repositories/supabase_sihama_repository.dart`.
   Ini memisahkan UI dari format API dan tabel Supabase.

**Jalur umum sebuah aksi:** pengguna menekan tombol → widget mengumpulkan input
→ repository/Auth service mengirim request melalui SDK → Supabase memvalidasi
JWT, kebijakan, dan aturan database → SDK menerima data/error → repository
memetakan hasil → UI memperbarui tampilan.

## 3. Identitas, sesi, dan peran

### 3.1 Pendaftaran

1. Form mengirim nama, email, dan kata sandi ke
   `SupabaseAuthService.submit(registering: true)`.
2. SDK memanggil Supabase Auth `signUp`; nama dikirim sebagai metadata
   `full_name`, bersama redirect `sihama://auth-callback`.
3. Trigger `on_auth_user_created` di PostgreSQL membuat baris awal pada
   `public.profil_petani`: `pengguna_id` sama dengan UUID Auth, peran akses
   `pelapor`, nama dari metadata, dan status akun `aktif`.
4. Jika konfirmasi email aktif, Auth dapat mengembalikan tanpa sesi. Aplikasi
   meminta pengguna memeriksa email dan masuk setelah konfirmasi.
5. Setelah sesi tersedia, Auth state listener memicu pemuatan ulang akses akun.

Pendaftaran mandiri membuat akun Pelapor. Peran Penyuluh/Mitra Toko bukan pilihan
bebas dari form pendaftaran; pengguna Pelapor mengajukan verifikasi dan admin
yang mengubah peran setelah peninjauan. Peran Admin dibuat oleh pemilik proyek
melalui pengaturan awal tepercaya.

### 3.2 Login dan pemulihan sesi

1. Login menggunakan `signInWithPassword(email, password)` ke Supabase Auth.
2. Auth mengembalikan sesi/token. Token disimpan aman di perangkat agar sesi
   dapat dipulihkan saat aplikasi dibuka kembali.
3. Aplikasi membaca `profil_petani` untuk `peran_akses` dan `status_akun`, lalu
   membaca permintaan verifikasi terakhir serta notifikasi akun terakhir.
4. Status `aktif` dan peran menentukan akses UI. Status
   `menunggu_verifikasi` atau `nonaktif` menampilkan layar pemberitahuan akses
   terbatas. Pemeriksaan status pada UI bukan satu-satunya perlindungan:
   kebijakan database juga mensyaratkan status akun aktif.
5. Lupa kata sandi mengirim email reset melalui Auth dengan deep link aplikasi.
   Setelah callback pemulihan, pengguna mengubah kata sandi pada sesi pemulihan.

Kegagalan saat membaca profil tidak dianggap sebagai login berhasil: aplikasi
menampilkan error pemulihan sesi dan menyediakan tombol coba lagi.

### 3.3 Peran dan otorisasi sebenarnya

`public.current_access_role()` mengembalikan peran dari `profil_petani` hanya
untuk pengguna yang berstatus `aktif`. Di sisi server, RLS menggunakan helper
ini bersama `auth.uid()`. Contoh prinsipnya:

- Pelapor melihat dan mengubah laporan miliknya.
- Penyuluh dapat membaca laporan untuk ditinjau; hanya penyuluh yang boleh
  mengubah status/diagnosis/rekomendasi laporan.
- Mitra Toko mengelola produk yang kolom `dibuat_oleh`-nya adalah UID miliknya.
- Pesanan dibatasi untuk pelanggan atau toko yang menjadi penjual.
- Admin melakukan pekerjaan administratif melalui RPC dengan pemeriksaan peran
  admin di dalam fungsi tersebut.

Karena RLS memeriksa tiap request, mengganti nilai UID/peran pada request dari
APK tidak seharusnya memberi akses ke baris akun lain. Publishable key bukan
kunci admin dan bukan pengganti kebijakan RLS.

## 4. Data dan tabel utama

Nama tabel/kolom aplikasi menggunakan Bahasa Indonesia. Model Flutter memakai
nama properti internal yang lebih umum; repository memetakan dua bentuk itu.

| Data | Tabel/relasi | Isi/peran |
|---|---|---|
| Akun SIHAMA | `auth.users`, `profil_petani` | Identitas Auth, nama, UID, peran akses, status, kontak/wilayah. |
| Profil spesifik | `profil_penyuluh`, `profil_toko` | Sertifikasi/lembaga Penyuluh dan nama/legalitas toko. |
| Laporan | `laporan`, `laporan_gejala` | Kondisi tanaman, pemilik, status tinjauan, diagnosis/rekomendasi, foto path, dan gejala terpilih. |
| Referensi diagnosis | `penyakit`, `gejala`, `penyakit_gejala`, `penyakit_produk` | Informasi penyakit, daftar gejala, dan tautan produk terkait. |
| Katalog | `produk` | Nama, kategori, harga, stok, deskripsi, pemilik toko, dan path foto. |
| Pesanan | `pesanan`, `rincian_pesanan` | Pelanggan, toko, laporan yang dirujuk, alamat, total/status, snapshot rincian item, dan bukti transfer. |
| Chat laporan | `pesan_percakapan` | Pesan yang terhubung ke laporan serta identitas pengirim yang ditetapkan trigger. |
| Notifikasi aktivitas | `notifikasi` | Notifikasi laporan/pesanan yang dibuat trigger database. |
| Verifikasi/admin | `permintaan_verifikasi`, `dokumen_verifikasi`, `notifikasi_akun`, `log_aktivitas` | Pengajuan dan dokumen, pemberitahuan akun, serta jejak aksi admin. |

Relasi penting: laporan mengacu ke pemilik Auth; gejala laporan disimpan sebagai
baris relasi, bukan teks bebas saja; pesanan memiliki item rinci; foto dan
dokumen disimpan di Storage, sementara database menyimpan path-nya. Dengan
demikian, database tidak menyimpan byte file.

## 5. Alur laporan dan tinjauan Penyuluh

### 5.1 Mengirim laporan (Pelapor)

1. UI mengumpulkan tanaman, lokasi, deskripsi, tanggal, gejala terpilih, dan
   foto opsional. Form menyiapkan ID laporan.
2. Repository mencari ID itu terlebih dahulu untuk menangani pengiriman ulang.
   Bila ID sudah dimiliki pengguna yang sama, operasi dianggap sudah pernah
   berhasil; jika milik pihak lain, request ditolak.
3. Untuk foto, repository mengenali signature JPEG/PNG, lalu mengunggahnya ke
   bucket privat dengan pola `reports/<UID>/<ID>.<jpg|png>`. Berkas belum
   menjadi laporan sampai referensi DB berhasil disimpan.
4. Repository mengirim insert ke `laporan`, menetapkan `pemilik_id` dari sesi
   aktif (bukan mengandalkan nilai dari form), status awal `Diajukan`, dan path
   foto.
5. Repository menyimpan gejala terpilih pada `laporan_gejala`. Relasi
   diperbarui sebagai satu set agar gejala lama tidak tertinggal saat diedit.
6. RLS memastikan pemilik sama dengan `auth.uid()`, role adalah `pelapor`,
   status awal `Diajukan`, dan diagnosis/rekomendasi masih kosong.
7. Trigger setelah insert membuat notifikasi “Laporan baru menunggu
   peninjauan” bagi akun Penyuluh.
8. Jika database/relasi gagal setelah foto terunggah, repository mencoba
   menghapus file yang belum terpakai. Jika pembersihan juga gagal, error
   gabungan ditampilkan ke pemanggil, bukan dibuat seolah operasi sukses.

Insert laporan dan unggah Storage adalah dua request berbeda, jadi keduanya
bukan satu transaksi PostgreSQL. Repository menangani file orphan dengan upaya
kompensasi (hapus file ketika penyimpanan DB gagal).

### 5.2 Membaca daftar dan indikasi awal

Repository mengambil `laporan` beserta `laporan_gejala`, referensi `penyakit`,
dan `gejala`. Foto diunduh melalui Storage API yang terautentikasi dan dapat
disimpan di cache memori repository. RLS tetap membatasi laporan sesuai peran.

Indikasi awal dihitung pada aplikasi dari gejala yang dipilih dan referensi
diagnosis melalui dataset/helper lokal. Ini bukan panggilan model AI atau
diagnosis klinis di Supabase. Diagnosis akhir dan rekomendasi yang diberikan
Penyuluh disimpan sebagai data laporan.

### 5.3 Peninjauan Penyuluh

1. Penyuluh membaca laporan melalui query yang sama; RLS memberi akses baca
   kepada role Penyuluh aktif.
2. Layar memilih diagnosis dan produk/rekomendasi dari referensi.
3. Repository mengirim update `laporan`. UID pemilik laporan dipertahankan;
   untuk aksi Penyuluh, repository mencatat UID Penyuluh sebagai
   `penyuluh_id`.
4. Trigger `protect_report_review_fields` menolak perubahan `status`,
   `diagnosis`, atau `rekomendasi` kecuali role aktif adalah Penyuluh.
5. Perubahan status memicu trigger notifikasi ke pemilik laporan.
6. Pengambilan data laporan oleh UI diperbarui lewat Realtime atau refresh
   berkala sebagai fallback.

Penghapusan laporan oleh pengguna berizin menghapus baris laporan dan relasi
yang mengikuti foreign key. Repository kemudian menghapus foto di Storage;
karena penghapusan database dan file juga terpisah, kegagalan hapus file
dilaporkan eksplisit.

## 6. Diagnosis dan gejala

- Pengguna terautentikasi dapat membaca referensi penyakit, gejala, dan relasi
  diagnosis yang disediakan database.
- Penyuluh aktif dapat membuat, mengubah, dan menghapus referensi diagnosis.
- Saat mengubah penyakit, repository menyelaraskan relasi penyakit-gejala dan
  penyakit-produk. Nama gejala dari teks referensi dibuat/di-upsert dahulu,
  kemudian ID-nya dipakai untuk tabel relasi.
- Database tetap memeriksa hak Penyuluh melalui RLS, sekalipun UI hanya
  menampilkan alat edit untuk peran tertentu.
- Sumber data awal dapat disediakan oleh `supabase/seed.sql`; seed bukan proses
  yang otomatis dijalankan setiap kali aplikasi dibuka.

## 7. Produk, checkout, dan pesanan

### 7.1 Katalog dan produk Mitra Toko

1. Pengguna terautentikasi membaca daftar produk; UI mengunduh foto berdasarkan
   `jalur_foto`, lalu repository memetakan pemilik untuk menandai produk milik
   akun saat ini.
2. Mitra Toko membuat baris produk dengan `dibuat_oleh` diisi dari sesi aktif.
3. Jika ada foto, repository mengunggah ke
   `products/<UID>/<product-id>.<jpg|png>`, lalu menulis path ke baris produk.
4. Jika unggah atau update path gagal, repository mencoba menghapus foto dan
   baris produk parsial. Untuk penggantian foto, foto lama baru dihapus setelah
   update database berhasil.
5. RLS membatasi insert/update/delete hanya untuk Mitra Toko aktif dan produk
   miliknya. Toko lain dapat melihat produk katalog, tetapi bukan mengubah data
   toko tersebut.

### 7.2 Membuat pesanan Pelapor

1. Pelapor memilih produk dan jumlah, mengisi nama/kontak/alamat, memilih
   laporan miliknya yang berstatus **Selesai Ditinjau**, lalu melampirkan bukti
   transfer.
2. Repository mengunggah bukti terlebih dahulu ke
   `orders/<UID>/<order-id>.<jpg|png>`.
3. Repository memanggil RPC `place_market_order` dengan ID pesanan, ID laporan,
   informasi pelanggan, daftar `{product_id, quantity}`, dan path bukti.
4. Fungsi PostgreSQL berjalan dengan hak terkontrol (`SECURITY DEFINER`) dan
   memeriksa:
   - pemanggil masuk dan merupakan Pelapor aktif;
   - laporan benar milik pemanggil dan sudah `Selesai Ditinjau`;
   - nama/kontak/alamat, item, ID produk, dan jumlah valid;
   - path bukti dimulai dengan `orders/<UID>/` dan objeknya benar ada;
   - tiap produk tersedia, stok cukup, memiliki toko yang valid, dan seluruh
     produk dalam satu pesanan berasal dari satu toko.
5. Fungsi mengunci baris produk (`FOR UPDATE`), menghitung harga dari data
   database (bukan harga kiriman aplikasi), mengurangi stok, membuat snapshot
   `rincian`/total, menetapkan penjual dan pelanggan dari data terverifikasi,
   lalu menyimpan `pesanan` serta `rincian_pesanan`.
6. Semua langkah database dalam RPC berada dalam satu transaksi PostgreSQL.
   Jika validasi/insert gagal, perubahan stok dan baris pesanan di-rollback.
   File Storage yang sudah terunggah berada di luar transaksi; repository
   mencoba menghapus bukti jika RPC gagal.
7. Trigger pesanan baru membuat notifikasi kepada Mitra Toko.

### 7.3 Pembaruan status pesanan

Mitra Toko memanggil RPC `update_market_order_status`. Server memastikan
pengguna adalah Mitra Toko aktif dan merupakan `penjual_id` pesanan, mengunci
pesanan, lalu menerima hanya transisi berikut:

```text
Dipesan  → Diproses atau Dibatalkan
Diproses → Dikirim atau Dibatalkan
Dikirim  → Selesai
```

Pembatalan mengembalikan stok produk ke toko terkait. Setelah status berubah,
trigger mengirim notifikasi kepada pelanggan. Nilai status dari UI tidak
langsung dipercaya; transisi divalidasi di fungsi database.

## 8. Chat dan notifikasi

### Chat per laporan

- Query chat difilter berdasarkan `laporan_id`, diurutkan menurut waktu kirim
  dan ID.
- Pengguna tidak dapat mengirim pesan untuk laporan yang tidak berhak ia akses:
  RLS menerima Penyuluh aktif atau pemilik laporan.
- Saat insert, trigger `set_chat_sender_identity` menimpa UID, nama, dan label
  peran pengirim dengan nilai dari sesi/profil database. Data identitas kiriman
  klien tidak dijadikan sumber kebenaran.
- Layar chat saat ini memperbarui percakapan berkala (sekitar 5 detik); ini
  berbeda dari stream Realtime tabel.

### Notifikasi

Ada dua kelompok notifikasi:

1. `notifikasi`: notifikasi aktivitas laporan/pesanan yang dibuat trigger
   PostgreSQL. Contohnya Penyuluh mendapat notifikasi laporan baru, pemilik
   laporan mendapat perubahan status, toko mendapat pesanan baru, dan pelanggan
   mendapat perubahan status pesanan.
2. `notifikasi_akun`: notifikasi status akun/verifikasi/admin dan laporan yang
   dihapus otomatis. Baris ini terikat ke UID pemilik.

Repository mengambil kedua tabel, menggabungkannya, mengurutkan berdasarkan
waktu, lalu memetakan ID notifikasi akun menjadi ID negatif hanya sebagai
penanda internal. Saat ditandai terbaca, ia memilih tabel yang sesuai dan
database tetap memeriksa kepemilikan.

## 9. Pengajuan verifikasi dan panel Admin

### Pengajuan peran

1. Pengguna Pelapor aktif mengisi detail dan dokumen tujuan Penyuluh atau Mitra
   Toko.
2. Repository memvalidasi ekstensi/MIME, membuat path unik
   `verifikasi/<UID>/<token>/<jenis>.<ext>`, lalu mengunggah tiap dokumen ke
   bucket.
3. Setelah unggahan, repository memanggil RPC
   `submit_verification_request` dengan detail dan daftar metadata dokumen.
4. Fungsi memeriksa role/status pemohon, tipe target, format data, dokumen wajib,
   tipe MIME yang diizinkan, kepemilikan prefix UID, keberadaan objek Storage,
   dan satu pengajuan menunggu per pengguna.
5. Fungsi menyimpan pengajuan dan dokumen, mengubah akun menjadi
   `menunggu_verifikasi`, membuat notifikasi akun, dan menulis log aktivitas.
   Perubahan database ini berada dalam satu panggilan RPC.
6. Jika request gagal setelah upload, repository mencoba menghapus seluruh file
   sementara; error pembersihan juga dilaporkan.

Kebutuhan dokumen backend: Penyuluh melampirkan `sertifikat_kompetensi` dan
`surat_penugasan`; Mitra Toko melampirkan `legalitas_usaha`.

### Tindakan Admin

Repositori admin memakai RPC, bukan memberi klien akses tulis bebas ke seluruh
tabel admin:

| RPC | Fungsi |
|---|---|
| `admin_dashboard_summary` | Ringkasan jumlah akun, verifikasi menunggu, akun aktif/nonaktif. |
| `admin_list_accounts` | Daftar akun untuk panel. |
| `admin_list_verification_requests` | Antrean verifikasi beserta dokumen dan status. |
| `admin_list_activity` | Log aktivitas administratif. |
| `admin_review_verification` | Setujui/tolak pengajuan dengan alasan saat ditolak. |
| `admin_set_account_status` | Aktifkan/nonaktifkan akun dengan validasi dan alasan. |

Admin memperoleh URL bertanda tangan (signed URL) dokumen dengan masa berlaku
300 detik; bucket tetap privat. Saat disetujui, fungsi mengubah peran/status,
membuat profil detail Penyuluh/Toko, notifikasi, dan log. Saat ditolak, status
akun dikembalikan aktif sebagai Pelapor, alasan penolakan disimpan, dan
notifikasi/log dibuat. Setiap fungsi memeriksa role admin server-side. Admin
tidak dapat mengubah status akun sendiri melalui fungsi panel.

## 10. Supabase Storage dan siklus file

Bucket `sihama-media` bersifat **privat**, dengan batas ukuran 5 MB per file.
Schema mengizinkan MIME JPEG, PNG, dan PDF; alur foto pada repository menerima
JPEG/PNG, sementara dokumen verifikasi menerima PDF/JPEG/PNG.

| Prefix | Kegunaan | Akses umum |
|---|---|---|
| `reports/<UID>/...` | Foto laporan | Pelapor pemilik mengelola; Penyuluh dapat membaca dan menghapus sesuai kebijakan. |
| `products/<UID>/...` | Foto katalog | Mitra Toko pemilik mengelola; pengguna terautentikasi dapat membaca foto katalog. |
| `orders/<UID>/...` | Bukti transfer | Pelapor pemilik mengelola; toko terkait dapat membaca bukti sesuai relasi pesanan. |
| `verifikasi/<UID>/...` | Dokumen pengajuan | Diunggah oleh pemohon; pemohon/admin membaca sesuai RLS; signed URL admin berjangka pendek. |

Pola path dan kebijakan Storage memeriksa prefix serta UID/peran. Tidak ada
tautan publik permanen untuk media privat. Aplikasi meminta download lewat
Storage SDK yang membawa sesi. Karena operasi file dan SQL tidak satu transaksi,
repository mengunggah dahulu, menyimpan path setelahnya, dan melakukan
kompensasi hapus ketika langkah berikut gagal.

## 11. Realtime dan penyegaran layar

Migrasi `20261205_realtime_publication.sql` memasukkan tabel SIHAMA terkait ke
publication `supabase_realtime`. Repository memasang channel perubahan
PostgreSQL pada tabel yang diminta layar. Perubahan menjadi sinyal untuk
memanggil ulang query repository; payload event bukan pengganti pembacaan data
berizin.

- Pada shell aplikasi, Realtime aktif untuk pengguna non-admin. Jika tersambung,
  layar menjadwalkan refresh ringan setelah perubahan dan menghentikan timer
  polling.
- Jika Realtime gagal/putus, shell memakai refresh sekitar setiap 5 detik dan
  memberi pesan bahwa fallback sedang digunakan.
- Panel Admin mempunyai subscription/polling tersendiri.
- Layar chat dan beberapa alur checkout/review juga menggunakan timer refresh
  terpisah.
- Saat aplikasi kembali ke foreground, data dimuat ulang; timer berhenti ketika
  aplikasi tidak aktif.

Supabase Auth dan konektivitas proyek juga dipantau oleh aplikasi. Status
koneksi hanya membantu memberi umpan balik UI, bukan membuktikan bahwa setiap
request bisnis berhasil.

## 12. Penghapusan otomatis laporan yang tidak diambil

Fitur ini berjalan di server, tidak memerlukan APK terbuka:

1. Migrasi menambah `dibuat_pada` dan `pembersihan_dijadwalkan_pada` pada
   `laporan`, indeks parsial untuk laporan berstatus `Diajukan` tanpa
   `penyuluh_id`, serta trigger untuk mencegah klien mengubah waktu/klaim.
2. `pg_cron` menjalankan job `sihama-cleanup-unclaimed-reports` setiap jam.
   `pg_net` mengirim POST ke Edge Function dengan publishable key dan secret
   khusus dari Supabase Vault. Secret itu tidak disimpan di APK.
3. `cleanup-unclaimed-reports` memeriksa header `x-cleanup-secret`, lalu memakai
   `service_role` yang hanya tersedia sebagai secret lingkungan Edge Function.
4. RPC `claim_expired_unclaimed_reports` memilih batch paling banyak 100,
   menggunakan `FOR UPDATE SKIP LOCKED`, dan mengklaim laporan berstatus
   `Diajukan`, belum memiliki Penyuluh, serta lebih tua dari 7 hari. Klaim lama
   dapat dicoba lagi setelah 30 menit.
5. Edge Function menghapus foto laporan via Storage API dahulu.
6. Jika hapus foto gagal, function melepas klaim agar dapat dicoba kembali dan
   tidak menghapus data laporan.
7. Jika foto berhasil dihapus, RPC finalisasi memeriksa kembali syarat laporan,
   membuat `notifikasi_akun` bagi pemilik, lalu menghapus baris laporan. Jika
   finalisasi gagal, klaim dilepas untuk percobaan ulang.
8. Fungsi klaim/lepas/finalisasi hanya dapat dipanggil role `service_role`.

Jadi laporan yang sudah ditugaskan kepada Penyuluh tidak masuk kriteria.
Penghapusan terjadi pada pemeriksaan cron berikutnya setelah melewati 7 hari,
bukan tepat pada detik ke-7 hari.

## 13. Penghapusan akun

1. UI meminta konfirmasi dan kata sandi pengguna.
2. `SupabaseAuthService` memeriksa bahwa sesi punya email, mengautentikasi ulang
   dengan `signInWithPassword`, dan memastikan UID hasil autentikasi sama dengan
   akun aktif.
3. APK memanggil Edge Function `delete-account` dengan bearer token sesi. APK
   **tidak** mengirim `service_role`.
4. Function memvalidasi JWT menggunakan Auth Admin `getUser(accessToken)`.
   Request tanpa token valid ditolak.
5. Function menelusuri prefix UID pada folder `reports`, `orders`, `products`,
   dan `verifikasi`, lalu menghapus objek Storage dalam batch.
6. Function menghapus produk milik UID tersebut, kemudian menghapus pengguna
   melalui Auth Admin. Foreign key/cascade membersihkan data terkait; referensi
   pesanan sebagai penjual dapat mengikuti aturan `ON DELETE SET NULL`.
7. Hanya setelah Edge Function sukses, aplikasi menutup sesi lokal dan
   membersihkan cache media.

Jika penghapusan file/produk gagal, function mengembalikan error dan belum
melanjutkan ke penghapusan akun Auth. Dengan begitu kegagalan tidak ditampilkan
sebagai berhasil. Penghapusan melibatkan beberapa layanan, bukan satu transaksi
lintas Storage/PostgreSQL/Auth.

## 14. Keamanan yang perlu dijelaskan saat presentasi

1. **Token menentukan identitas.** `auth.uid()` berasal dari JWT yang diverifikasi
   Supabase, bukan dari UID yang dipercaya begitu saja dari body aplikasi.
2. **RLS adalah batas data.** Tabel sensitif mengaktifkan RLS; kepemilikan dan
   role diperiksa pada server untuk setiap operasi.
3. **Peran khusus dibatasi.** Review laporan, transaksi, verifikasi admin, dan
   pengubahan status pesanan memakai trigger/RPC dengan validasi server.
4. **Harga/stok bukan dari APK.** RPC membaca harga/stok terbaru di database,
   mengunci baris, menghitung total, dan mengurangi stok di sisi PostgreSQL.
5. **Storage bukan publik.** Bucket privat, path berpola UID, policy per prefix,
   batas ukuran/MIME, download terautentikasi, dan signed URL admin berumur
   pendek.
6. **Kunci rahasia tidak ada di APK.** Publishable key memang publik; password
   database dan `service_role` hanya boleh berada di lingkungan tepercaya
   server. Secret cron disimpan di Vault/Edge Function.
7. **RPC `SECURITY DEFINER` tetap diperiksa.** Fungsi memakai `search_path`
   eksplisit, membatasi `EXECUTE`, dan memeriksa sesi/peran/objek yang diminta.
8. **Error tidak disamarkan.** Operasi kritis memunculkan error; untuk langkah
   upload yang gagal disusul kegagalan pembersihan, aplikasi menyampaikan kedua
   masalah tersebut.

## 15. Daftar alur cepat untuk presentasi

```text
Daftar → Supabase Auth → trigger membuat profil Pelapor → konfirmasi email
Login → Auth mengeluarkan sesi → sesi tersimpan aman → aplikasi baca profil/peran
Lapor → upload foto Storage → insert laporan + gejala → notifikasi Penyuluh
Review → Penyuluh update diagnosis/status → trigger → notifikasi Pelapor
Belanja → upload bukti → RPC validasi laporan/produk/stok → stok dan pesanan tersimpan
Status pesanan → RPC validasi toko/transisi → update status/stok → notifikasi pelanggan
Verifikasi → upload dokumen → RPC simpan pengajuan → Admin tinjau → role/status berubah
Perubahan data → Realtime memberi sinyal → APK query ulang (atau polling fallback)
Hapus akun → verifikasi ulang password → Edge Function bersihkan file/data/Auth
Cron tiap jam → Edge Function cleanup → hapus foto → finalisasi laporan lama + notifikasi
```

## 16. Lokasi kode dan konfigurasi pendukung

- Bootstrap Flutter dan Supabase:
  [`lib/main.dart`](../lib/main.dart), [`lib/app.dart`](../lib/app.dart)
- Konfigurasi URL/key/redirect:
  [`lib/core/config/supabase_config.dart`](../lib/core/config/supabase_config.dart)
- Penyimpanan aman sesi:
  [`lib/core/security/supabase_secure_session_storage.dart`](../lib/core/security/supabase_secure_session_storage.dart)
- Repository/Auth:
  [`lib/features/auth/data/repositories/supabase_auth_service.dart`](../lib/features/auth/data/repositories/supabase_auth_service.dart),
  [`lib/features/sihama/data/repositories/supabase_sihama_repository.dart`](../lib/features/sihama/data/repositories/supabase_sihama_repository.dart),
  [`lib/features/admin/data/supabase_admin_repository.dart`](../lib/features/admin/data/supabase_admin_repository.dart)
- Aturan tabel, trigger, RPC, dan Storage:
  [`supabase/schema.sql`](../supabase/schema.sql)
- Verifikasi dan fungsi admin:
  [`supabase/migrations/20261204_admin_verification.sql`](../supabase/migrations/20261204_admin_verification.sql)
- Publication Realtime:
  [`supabase/migrations/20261205_realtime_publication.sql`](../supabase/migrations/20261205_realtime_publication.sql)
- Cleanup terjadwal:
  [`supabase/migrations/20261206_expire_unclaimed_reports.sql`](../supabase/migrations/20261206_expire_unclaimed_reports.sql),
  [`supabase/functions/cleanup-unclaimed-reports/index.ts`](../supabase/functions/cleanup-unclaimed-reports/index.ts)
- Penghapusan akun:
  [`supabase/functions/delete-account/index.ts`](../supabase/functions/delete-account/index.ts)
- Langkah konfigurasi/deploy dan pengujian:
  [`supabase/README.md`](../supabase/README.md)

## 17. Catatan untuk demo dan tanya-jawab

- Data demo SQLite bukan antrean offline dan tidak otomatis disalin ke project
  Supabase.
- SQL Editor atau service role tidak dapat dipakai sebagai bukti RLS berfungsi;
  uji menggunakan JWT dari beberapa akun/peran yang berbeda.
- Perubahan data membutuhkan koneksi internet. Realtime mempercepat
  penyegaran, sedangkan polling fallback membantu tampilan tetap terbarui saat
  Realtime tidak tersedia.
- Akun Admin awal harus dibuat oleh pemilik proyek; jangan menyediakan
  pengubahan role Admin dari APK.
- Lakukan pengujian file, transaksi stok, izin lintas pengguna, verifikasi, dan
  penghapusan akun di staging sebelum demonstrasi produksi.
