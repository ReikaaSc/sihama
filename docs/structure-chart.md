# Structure Chart SIHAMA

Structure chart berikut menggambarkan hierarki modul, kendali, dan aliran data utama SIHAMA. Diagram dibaca dari level atas ke bawah; arah panah menggambarkan pemanggilan atau aliran data antar modul.

```mermaid
flowchart TD
    MAIN["main.dart\nBootstrap aplikasi"] --> APP["SihamaApp\nPengendali sesi, peran, koneksi"]

    APP --> AUTH_UI["Auth Module\nLogin, registrasi, pemulihan"]
    APP --> SHELL["SihamaShell\nNavigasi dan state utama"]
    APP --> AUTH_CTRL["SupabaseAuthService"]

    AUTH_UI --> AUTH_REPO["AuthRepository"]
    AUTH_REPO -.implementasi.-> AUTH_CTRL
    AUTH_CTRL --> SUPABASE_AUTH["Supabase Auth"]
    AUTH_CTRL --> SECURE_STORE["Secure Session Storage"]
    AUTH_CTRL --> APP

    SHELL --> PROFILE["Profil"]
    SHELL --> REPORT["Laporan"]
    SHELL --> DIAGNOSIS["Diagnosis"]
    SHELL --> MARKET["Pasar"]
    SHELL --> CHAT["Percakapan"]
    SHELL --> NOTIFICATION["Notifikasi"]

    PROFILE --> PROFILE_OP["Kelola profil\nTambah, lihat, ubah, hapus akun"]
    REPORT --> REPORT_OP["Kelola laporan\nTambah, lihat, ubah, hapus"]
    DIAGNOSIS --> DIAGNOSIS_OP["Kelola diagnosis\nGejala dan referensi penyakit"]
    MARKET --> PRODUCT_OP["Kelola produk\nKatalog, stok, foto"]
    MARKET --> ORDER_OP["Kelola pesanan\nCheckout dan status"]
    CHAT --> CHAT_OP["Kelola pesan laporan"]
    NOTIFICATION --> NOTIFICATION_OP["Baca dan tandai notifikasi"]

    PROFILE_OP --> SIHAMA_REPO["SihamaRepository"]
    REPORT_OP --> SIHAMA_REPO
    DIAGNOSIS_OP --> SIHAMA_REPO
    PRODUCT_OP --> SIHAMA_REPO
    ORDER_OP --> SIHAMA_REPO
    CHAT_OP --> CHAT_REPO["SihamaChatRepository"]
    NOTIFICATION_OP --> SIHAMA_REPO

    SIHAMA_REPO -.implementasi daring.-> SUPABASE_REPO["SupabaseSihamaRepository"]
    SIHAMA_REPO -.implementasi lokal.-> SQLITE_REPO["SihamaDatabase"]
    CHAT_REPO -.implementasi.-> SUPABASE_REPO
    CHAT_REPO -.implementasi.-> SQLITE_REPO

    SUPABASE_REPO --> SUPABASE_DB["Supabase PostgreSQL"]
    SUPABASE_REPO --> SUPABASE_STORAGE["Supabase Storage\nsihama-media"]
    SUPABASE_REPO --> RPC["SQL RPC\nplace_market_order\nupdate_market_order_status"]

    SQLITE_REPO --> SQLITE["SQLite"]
    RPC --> SUPABASE_DB

    APP -.role.-> ROLE{"SihamaRole"}
    ROLE --> PELAPOR["Pelapor"]
    ROLE --> PENYULUH["Penyuluh"]
    ROLE --> TOKO["Mitra Toko"]

    PELAPOR --> REPORT
    PELAPOR --> MARKET
    PENYULUH --> REPORT
    PENYULUH --> DIAGNOSIS
    TOKO --> PRODUCT_OP
    TOKO --> ORDER_OP
```

## Modul tingkat tinggi

| Modul | Tanggung jawab | Masukan utama | Keluaran utama |
|---|---|---|---|
| `main.dart` | Bootstrap aplikasi dan inisialisasi Supabase | URL, publishable key, sesi lokal | Widget akar aplikasi |
| `SihamaApp` | Mengelola sesi, koneksi, pemulihan, peran, dan pemilihan layar | Status autentikasi dan internet | Perintah ke layar autentikasi atau shell |
| `Auth Module` | Menangani login, registrasi, lupa kata sandi, dan hapus akun | Email, nama, kata sandi | Sesi dan `SihamaRole` |
| `SihamaShell` | Menyediakan navigasi role-based dan memuat data awal | Peran, repository, data pengguna | State UI dan aksi pengguna |
| `Profil` | Menampilkan serta mengubah data akun dan detail peran | `FarmerProfile` | Profil tersimpan |
| `Laporan` | Mengelola pelaporan, peninjauan, gambar, dan status | `CropReport`, foto | Laporan tersimpan |
| `Diagnosis` | Mengelola gejala, penyakit, dan referensi diagnosis | `DiagnosisReference`, `Symptom` | Referensi diagnosis diperbarui |
| `Pasar` | Mengelola katalog produk, pesanan, bukti transfer, dan stok | `MarketProduct`, `MarketOrder` | Produk atau pesanan tersimpan |
| `Percakapan` | Mengirim dan memuat percakapan berdasarkan laporan | `ChatMessage`, report ID | Riwayat percakapan |
| `Notifikasi` | Membaca notifikasi dan mengubah status baca | ID notifikasi | Notifikasi sudah dibaca |

## Kontraktor dan implementasi data

- `AuthRepository` memisahkan UI autentikasi dari penyedia autentikasi.
- `SihamaRepository` memisahkan fitur domain dari sumber data Supabase atau SQLite.
- `SihamaChatRepository` khusus mengelola operasi pesan percakapan.
- `SupabaseSihamaRepository` menangani tabel, RPC, media, dan pemetaan model Supabase.
- `SihamaDatabase` merupakan implementasi SQLite untuk mode lokal, pengembangan, dan pengujian.

## Aliran kendali utama

1. `main.dart` menginisialisasi layanan Supabase.
2. `SihamaApp` memulihkan sesi dan menentukan peran pengguna.
3. `SihamaShell` memilih modul yang dapat diakses berdasarkan `SihamaRole`.
4. Modul presentasi memanggil kontrak repository.
5. Repository daring menjalankan operasi ke PostgreSQL, RPC, atau Storage.
6. Data dikonversi menjadi model domain lalu dikembalikan ke state UI.
