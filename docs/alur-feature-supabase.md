# Alur Fitur SIHAMA di Supabase

Dokumen ini berfokus pada urutan kerja fitur backend SIHAMA: request dari
aplikasi, layanan Supabase yang digunakan, pemeriksaan server, dan hasilnya.

## 1. Autentikasi dan pemuatan peran

```text
APK → Supabase Auth → sesi pengguna → PostgreSQL: profil & status → UI sesuai peran
```

1. APK mengirim email dan kata sandi ke Supabase Auth.
2. Auth memeriksa kredensial. Jika valid, Auth mengembalikan sesi/token yang
   disimpan aman di perangkat.
3. Saat pendaftaran baru, trigger database membuat baris `profil_petani` dengan
   peran awal `pelapor`. Konfirmasi email dapat diperlukan sebelum pengguna
   memperoleh sesi aktif.
4. APK membaca profil, status akun, pengajuan verifikasi terakhir, dan
   notifikasi akun.
5. Database memakai UID dari sesi dan `current_access_role()` untuk memeriksa
   akses. Peran hanya aktif bagi akun berstatus `aktif`.

**Hasil:** aplikasi menampilkan fitur sesuai peran. Pemeriksaan di UI mengatur
tampilan; RLS dan fungsi database tetap menjadi penjaga akses sebenarnya.

## 2. Fitur laporan

```text
Pelapor → upload foto (jika ada) → insert laporan + gejala → trigger notifikasi
Penyuluh → baca laporan → simpan tinjauan → trigger notifikasi pemilik
```

### Pelapor mengirim laporan

1. APK mengirim foto opsional ke bucket privat `sihama-media`, dengan path
   `reports/<UID>/<ID-laporan>.<jpg|png>`.
2. APK menyimpan laporan ke tabel `laporan` dan gejala terpilih ke
   `laporan_gejala`.
3. RLS memeriksa bahwa pengguna adalah Pelapor aktif dan `pemilik_id` sama
   dengan UID sesi. Status awal harus `Diajukan`.
4. Trigger database membuat notifikasi bagi Penyuluh.
5. Jika penyimpanan database gagal setelah foto berhasil diunggah, repository
   mencoba menghapus foto sementara.

### Penyuluh meninjau laporan

1. Penyuluh aktif membaca laporan melalui query yang diizinkan RLS.
2. Penyuluh memilih diagnosis dan menulis rekomendasi.
3. Database mengizinkan perubahan status/diagnosis/rekomendasi hanya untuk
   Penyuluh. Repository mempertahankan pemilik laporan dan mencatat UID
   Penyuluh pada penugasan.
4. Perubahan status memicu notifikasi untuk pemilik laporan.

Gejala laporan disimpan sebagai relasi, sedangkan indikasi awal dihitung di
aplikasi dari gejala dan referensi diagnosis. Diagnosis akhir Penyuluh disimpan
pada data laporan.

## 3. Fitur diagnosis dan gejala

```text
APK → query penyakit/gejala/relasi → PostgreSQL + RLS → data referensi
Penyuluh → perubahan referensi → RLS memeriksa role → tabel diagnosis diperbarui
```

- Pengguna terautentikasi dapat membaca referensi penyakit dan gejala.
- Penyuluh aktif dapat mengelola penyakit, gejala, dan relasinya.
- Relasi penyakit-gejala dan penyakit-produk disimpan pada tabel penghubung,
  bukan hanya sebagai teks pada layar.
- Seed data merupakan setup awal database; aplikasi tidak mengisi ulang data
  referensi setiap kali dibuka.

## 4. Fitur marketplace

### Produk Mitra Toko

```text
Mitra Toko → insert produk → upload foto → update path foto → katalog
```

1. Saat membuat produk, APK mengirim data dan UID toko dari sesi ke tabel
   `produk`.
2. Jika ada foto, file diunggah ke `products/<UID>/<ID-produk>.<jpg|png>`, lalu
   kolom `jalur_foto` diperbarui.
3. RLS mengizinkan Mitra Toko aktif mengelola produk miliknya; pengguna
   terautentikasi dapat membaca katalog.
4. Bila upload atau penyimpanan path gagal, aplikasi mencoba membersihkan file
   dan data produk parsial.

### Checkout dan pesanan

```text
Pelapor → upload bukti → RPC place_market_order → validasi & transaksi → pesanan
```

1. APK mengunggah bukti transfer ke `orders/<UID>/<ID-pesanan>.<jpg|png>`.
2. APK memanggil RPC `place_market_order` dengan laporan, item, jumlah,
   informasi pengiriman, dan path bukti.
3. RPC memeriksa bahwa pemanggil adalah Pelapor aktif dan laporan yang dipilih
   milik pemanggil serta berstatus `Selesai Ditinjau`.
4. RPC memastikan bukti transfer benar-benar tersimpan pada path UID pemanggil,
   memeriksa produk/jumlah/stok, dan memastikan semua produk berasal dari satu
   toko.
5. Database mengunci baris produk, mengambil harga dari database, menghitung
   total, mengurangi stok, lalu menyimpan `pesanan` dan `rincian_pesanan` dalam
   satu transaksi.
6. Trigger membuat notifikasi pesanan baru untuk Mitra Toko. Jika RPC gagal,
   aplikasi mencoba menghapus bukti yang sudah diunggah.

### Perubahan status pesanan

Mitra Toko mengubah status melalui RPC `update_market_order_status`. Server
memeriksa role, memastikan toko adalah penjual pada pesanan, dan hanya menerima
transisi yang sah:

```text
Dipesan → Diproses atau Dibatalkan
Diproses → Dikirim atau Dibatalkan
Dikirim → Selesai
```

Jika pesanan dibatalkan, stok dikembalikan. Perubahan status memicu notifikasi
untuk pelanggan.

## 5. Fitur verifikasi peran dan Admin

### Pengguna mengajukan verifikasi

```text
Pelapor → upload dokumen → RPC submit_verification_request → menunggu tinjauan
```

1. Pengguna mengunggah dokumen ke `verifikasi/<UID>/<token>/<jenis>.<ext>`.
2. APK mengirim detail dan metadata dokumen ke RPC
   `submit_verification_request`.
3. RPC memeriksa pemohon adalah Pelapor aktif, jenis peran tujuan, detail wajib,
   MIME/path/UID dokumen, serta kelengkapan dokumen.
4. Database menyimpan pengajuan dan dokumen, mengubah status akun menjadi
   `menunggu_verifikasi`, lalu membuat notifikasi dan log aktivitas.

Dokumen Penyuluh mencakup sertifikat kompetensi dan surat penugasan. Pengajuan
Mitra Toko memerlukan dokumen legalitas usaha.

### Admin meninjau pengajuan

1. Panel mengambil ringkasan, akun, pengajuan, dan aktivitas melalui RPC admin.
2. Admin membuka dokumen melalui signed URL sementara; bucket tetap privat.
3. RPC `admin_review_verification` memeriksa peran Admin dan status pengajuan.
4. Jika disetujui, fungsi mengubah peran/status akun dan membuat profil detail
   Penyuluh atau Toko.
5. Jika ditolak, alasan disimpan dan akun kembali aktif sebagai Pelapor.
6. Kedua hasil membuat notifikasi akun dan catatan aktivitas.

Migrasi [20261208_allow_admin_profile_role.sql](../supabase/migrations/20261208_allow_admin_profile_role.sql)
mengizinkan nilai `admin` pada constraint `peran_akses`. Migrasi itu tidak
sendirian memberi kewenangan Admin; RPC dan policy tetap memeriksa peran Admin.

## 6. Fitur Storage

Bucket `sihama-media` privat. Database menyimpan path file, sedangkan upload dan
download dilakukan lewat Supabase Storage API.

| Prefix | Kegunaan | Kontrol akses utama |
|---|---|---|
| `reports/<UID>/...` | Foto laporan | Pemilik laporan; Penyuluh sesuai policy. |
| `products/<UID>/...` | Foto produk | Toko pemilik mengelola; katalog dapat dibaca pengguna terautentikasi. |
| `orders/<UID>/...` | Bukti transfer | Pelapor pemilik dan toko yang terkait pesanan. |
| `verifikasi/<UID>/...` | Dokumen verifikasi | Pemohon/admin sesuai policy; dokumen Admin memakai signed URL. |

Policy memeriksa bucket, path UID, dan/atau relasi data. Batas bucket adalah
5 MB per file dengan MIME yang diizinkan JPEG, PNG, dan PDF. Foto pada alur
laporan/produk/bukti diproses sebagai JPEG atau PNG; dokumen verifikasi dapat
berupa PDF.

## 7. Notifikasi dan Realtime

```text
Perubahan tabel → trigger membuat notifikasi
Perubahan tabel → Realtime memberi sinyal → APK mengambil ulang data
```

- `notifikasi` berisi aktivitas laporan dan pesanan; trigger membuatnya saat
  data baru atau status berubah.
- `notifikasi_akun` berisi informasi verifikasi/status akun dan pemberitahuan
  cleanup.
- RLS membatasi pengguna membaca dan menandai notifikasi miliknya.
- Realtime mengirim sinyal perubahan untuk tabel yang dipublikasi. APK kemudian
  mengambil ulang data lewat query yang tetap tunduk pada RLS.
- Jika Realtime gagal, beberapa layar beralih ke refresh berkala.

## 8. Proses server: cleanup laporan

```text
pg_cron (tiap jam) → pg_net → cleanup Edge Function → Storage → RPC finalisasi
```

1. `pg_cron` menjadwalkan pemanggilan Edge Function setiap jam.
2. `pg_net` mengirim request menggunakan secret dari Supabase Vault.
3. Edge Function memeriksa secret khusus lalu memanggil RPC klaim dengan
   `service_role`.
4. RPC memilih maksimal 100 laporan `Diajukan`, belum ditugaskan kepada
   Penyuluh, dan berumur lebih dari 7 hari. Penguncian mencegah laporan yang
   sama diproses bersamaan.
5. Function menghapus foto dahulu. Jika gagal, klaim dilepas dan laporan tetap
   ada.
6. Jika foto berhasil dihapus, RPC finalisasi membuat notifikasi pemilik dan
   menghapus laporan. Secret `service_role` hanya tersedia di server.

## 9. Proses server: penghapusan akun

```text
Konfirmasi kata sandi → Edge Function + sesi → hapus file → hapus data/akun
```

1. Aplikasi meminta kata sandi dan memverifikasi ulang pengguna melalui Auth.
2. APK memanggil `delete-account` dengan bearer token sesi.
3. Edge Function memvalidasi token, lalu menghapus file pada prefix UID untuk
   laporan, pesanan, produk, dan verifikasi.
4. Function menghapus produk milik pengguna, lalu menghapus akun Auth.
5. Setelah sukses, aplikasi menutup sesi lokal dan membersihkan cache media.

Jika pembersihan file gagal, Function mengembalikan error dan tidak melanjutkan
ke penghapusan akun Auth.

## Ringkasan alur

```text
APK → Auth memverifikasi identitas
    → Database/RLS memeriksa izin
    → Storage menyimpan file bila diperlukan
    → PostgreSQL/RPC memvalidasi dan menyimpan data
    → Trigger/Realtime menjalankan efek lanjutan
    → APK menerima hasil dan memperbarui tampilan
```

Proses admin, penghapusan akun, dan cleanup laporan tetap diperiksa atau
dijalankan di sisi server; aplikasi klien tidak memegang `service_role`.
