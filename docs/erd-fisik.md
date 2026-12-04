# Diagram ERD Fisik SIHAMA

Diagram ini menggambarkan struktur akhir basis data yang dibentuk oleh `supabase/schema.sql`, termasuk tabel dan kolom yang ditambahkan melalui `ALTER TABLE`. Tabel `auth.users` dikelola oleh Supabase dan ditampilkan hanya untuk memperlihatkan relasi kunci asing. Nama tabel, kolom, dan tipe data SQL dipertahankan sesuai skema Supabase agar mudah dicocokkan dengan basis data.

Padanan nama tabel dalam diagram: `profil_petani` (profil petani), `profil_penyuluh` (profil penyuluh), `profil_toko` (profil toko), `laporan` (laporan), `referensi_diagnosis` (referensi diagnosis lama), `penyakit` (penyakit), `gejala` (gejala), `penyakit_gejala` (relasi penyakit dan gejala), `laporan_gejala` (relasi laporan dan gejala), `produk` (produk), `penyakit_produk` (relasi penyakit dan produk), `pesanan` (pesanan), `rincian_pesanan` (rincian pesanan), `pesan_percakapan` (pesan percakapan), dan `notifikasi` (notifikasi).

Relasi bergaris putus-putus menunjukkan pemetaan data saat pengisian awal/migrasi, bukan foreign key.

```mermaid
erDiagram
    AUTH_USERS {
        uuid id PK
    }

    PROFIL_PETANI {
        bigint id PK
        uuid pengguna_id FK,UK
        text nama
        text peran
        text peran_akses
        text wilayah
        text telepon
        text alamat
        timestamptz dibuat_pada
    }

    PROFIL_PENYULUH {
        uuid pengguna_id PK,FK
        text nomor_sertifikasi
        text lembaga
    }

    PROFIL_TOKO {
        uuid pengguna_id PK,FK
        text nama_toko
        text legalitas
    }

    LAPORAN {
        text id PK
        uuid pemilik_id FK
        bigint penyakit_id FK
        uuid penyuluh_id FK
        text tanaman
        text lokasi
        text deskripsi
        timestamptz tanggal
        text status
        text jalur_foto
        text diagnosis
        text rekomendasi
    }

    REFERENSI_DIAGNOSIS {
        text slug PK
        text nama
        text kategori
        text deskripsi_singkat
        text bagian_tanaman_terdampak
        text fase_pertumbuhan
        text gejala_awal
        text penyebab_umum
        text info_lanjutan
    }

    PENYAKIT {
        bigint id PK
        text slug_lama UK
        text nama UK
        text kategori
        text deskripsi
        text penanganan_umum
        text bagian_tanaman_terdampak
        text fase_pertumbuhan
        text gejala_awal
        text penyebab_umum
        text info_lanjutan
    }

    GEJALA {
        bigint id PK
        text nama UK
        text jalur_ikon
    }

    PENYAKIT_GEJALA {
        bigint penyakit_id PK,FK
        bigint gejala_id PK,FK
    }

    LAPORAN_GEJALA {
        text laporan_id PK,FK
        bigint gejala_id PK,FK
    }

    PRODUK {
        bigint id PK
        uuid dibuat_oleh FK
        text nama
        text kategori
        bigint harga
        integer stok
        text deskripsi
        text jalur_foto
    }

    PENYAKIT_PRODUK {
        bigint penyakit_id PK,FK
        bigint produk_id PK,FK
    }

    PESANAN {
        text id PK
        uuid pelanggan_id FK
        uuid penjual_id FK
        text laporan_id FK
        text nama_pelanggan
        text telepon_pelanggan
        text alamat_pengiriman
        timestamptz tanggal
        text status
        jsonb rincian
        bigint total_harga
        text jalur_bukti_transfer
    }

    RINCIAN_PESANAN {
        bigint id PK
        text pesanan_id FK
        bigint produk_id FK
        text nama_produk
        integer jumlah
        bigint harga_satuan
        bigint subtotal "GENERATED ALWAYS"
    }

    PESAN_PERCAKAPAN {
        bigint id PK
        text laporan_id FK
        uuid pengirim_id FK
        text peran_pengirim
        text nama_pengirim
        text pesan
        timestamptz dikirim_pada
    }

    NOTIFIKASI {
        bigint id PK
        uuid pengguna_id FK
        text laporan_id FK
        text pesanan_id FK
        text pesan
        timestamptz tanggal
        boolean sudah_dibaca
    }

    AUTH_USERS ||--o| PROFIL_PETANI : "profil akun"
    AUTH_USERS ||--o{ LAPORAN : "pemilik laporan"
    AUTH_USERS o|--o{ PRODUK : "pemilik produk"
    AUTH_USERS ||--o{ PESANAN : "pelanggan"
    AUTH_USERS o|--o{ PESANAN : "penjual"
    AUTH_USERS ||--o{ PESAN_PERCAKAPAN : "pengirim"
    AUTH_USERS ||--o{ NOTIFIKASI : "penerima"

    PROFIL_PETANI ||--o| PROFIL_PENYULUH : "detail penyuluh"
    PROFIL_PETANI ||--o| PROFIL_TOKO : "detail toko"

    PENYAKIT o|--o{ LAPORAN : "diagnosis laporan"
    PROFIL_PETANI o|--o{ LAPORAN : "penyuluh laporan"
    LAPORAN ||--o{ LAPORAN_GEJALA : "gejala laporan"
    GEJALA ||--o{ LAPORAN_GEJALA : "dipakai laporan"

    PENYAKIT ||--o{ PENYAKIT_GEJALA : "gejala penyakit"
    GEJALA ||--o{ PENYAKIT_GEJALA : "terkait penyakit"
    PENYAKIT ||--o{ PENYAKIT_PRODUK : "rekomendasi produk"
    PRODUK ||--o{ PENYAKIT_PRODUK : "produk rekomendasi"

    LAPORAN ||--o{ PESAN_PERCAKAPAN : "percakapan"
    LAPORAN o|--o{ PESANAN : "laporan terkait"
    PESANAN ||--o{ RINCIAN_PESANAN : "rincian pesanan"
    PRODUK o|--o{ RINCIAN_PESANAN : "produk terkait"

    LAPORAN o|--o{ NOTIFIKASI : "notifikasi laporan"
    PESANAN o|--o{ NOTIFIKASI : "notifikasi pesanan"
    REFERENSI_DIAGNOSIS o|..o| PENYAKIT : "slug ke slug_lama; pemetaan seed/migrasi"
```

## Kolom, nilai kosong, nilai bawaan, dan batasan

Semua kolom yang tidak ditandai `NULL` pada daftar ini wajib diisi (`NOT NULL`) menurut `schema.sql`. Kolom tanpa nilai bawaan tidak memperoleh nilai otomatis dari definisi tabel. Kolom `id` yang didefinisikan sebagai identity menggunakan `bigint generated by default as identity`; `auth.users.id` dikelola Supabase, sedangkan ID laporan dan pesanan bertipe `text`.

Keterangan notasi: `PK` = kunci utama, `FK` = kunci asing, `UK` = nilai unik, dan `NULL` = kolom boleh dikosongkan.

| Tabel | Kolom yang boleh kosong (`NULL`) | Nilai bawaan dan batasan penting |
|---|---|---|
| `profil_petani` | — | `pengguna_id` unik; `nama=''`, `peran='Petani'`, `peran_akses='pelapor'`, `wilayah=''`, `telepon=''`, `alamat=''`, `dibuat_pada=now()`; `peran_akses` dibatasi ke `pelapor`, `penyuluh`, `mitra_toko` |
| `profil_penyuluh` | — | `pengguna_id` PK/FK ke `profil_petani.pengguna_id`; `nomor_sertifikasi=''`, `lembaga=''` |
| `profil_toko` | — | `pengguna_id` PK/FK ke `profil_petani.pengguna_id`; `nama_toko=''`, `legalitas=''` |
| `laporan` | `penyakit_id`, `penyuluh_id`, `jalur_foto`, `diagnosis`, `rekomendasi` | `status='Diajukan'`; `pemilik_id` FK ke `auth.users.id` |
| `referensi_diagnosis` | — | Referensi diagnosis lama; seluruh kolom selain PK `slug` wajib diisi; deskripsi tambahan default `''` |
| `penyakit` | `slug_lama` | `slug_lama` unik; `nama` unik dan wajib; kolom deskriptif selain nama default `''` |
| `gejala` | `jalur_ikon` | `nama` unik dan wajib |
| `penyakit_gejala` | — | PK gabungan (`penyakit_id`, `gejala_id`) |
| `laporan_gejala` | — | PK gabungan (`laporan_id`, `gejala_id`) |
| `produk` | `dibuat_oleh`, `jalur_foto` | `harga >= 0`; `stok >= 0`, default `0`; `deskripsi=''` |
| `penyakit_produk` | — | PK gabungan (`penyakit_id`, `produk_id`) |
| `pesanan` | `penjual_id`, `laporan_id` | `tanggal=now()`, `status='Dipesan'`; status dibatasi ke `Dipesan`, `Diproses`, `Dikirim`, `Selesai`, `Dibatalkan`; `total_harga >= 0` |
| `rincian_pesanan` | `produk_id` | `jumlah > 0`; `harga_satuan >= 0`; `subtotal` generated dari `jumlah * harga_satuan` |
| `pesan_percakapan` | — | `dikirim_pada=now()` |
| `notifikasi` | `laporan_id`, `pesanan_id` | `tanggal=now()`, `sudah_dibaca=false`; minimal salah satu dari `laporan_id` atau `pesanan_id` wajib ada |

## Relasi kunci asing

- `profil_petani.pengguna_id` → `auth.users.id` (`UNIQUE`, `ON DELETE CASCADE`).
- `laporan.pemilik_id` → `auth.users.id` (`ON DELETE CASCADE`); `laporan.penyakit_id` → `penyakit.id` dan `laporan.penyuluh_id` → `profil_petani.pengguna_id` (`ON DELETE SET NULL`).
- `profil_penyuluh.pengguna_id` dan `profil_toko.pengguna_id` → `profil_petani.pengguna_id` (`ON DELETE CASCADE`).
- `produk.dibuat_oleh` → `auth.users.id` (`ON DELETE SET NULL`).
- `pesanan.pelanggan_id` → `auth.users.id` (`ON DELETE CASCADE`); `penjual_id` → `auth.users.id` (`ON DELETE SET NULL`); `laporan_id` → `laporan.id` (`ON DELETE SET NULL`).
- `penyakit_gejala.penyakit_id` dan `gejala_id` → masing-masing `penyakit.id` dan `gejala.id` (`ON DELETE CASCADE`).
- `laporan_gejala.laporan_id` → `laporan.id` (`ON DELETE CASCADE`); `gejala_id` → `gejala.id` (`ON DELETE RESTRICT`).
- `penyakit_produk` menghubungkan `penyakit.id` dan `produk.id` (keduanya `ON DELETE CASCADE`).
- `rincian_pesanan.pesanan_id` → `pesanan.id` (`ON DELETE CASCADE`); `produk_id` → `produk.id` (`ON DELETE SET NULL`).
- `pesan_percakapan.laporan_id` → `laporan.id` dan `pengirim_id` → `auth.users.id` (keduanya `ON DELETE CASCADE`).
- `notifikasi.pengguna_id` → `auth.users.id`, `laporan_id` → `laporan.id`, dan `pesanan_id` → `pesanan.id` (semuanya `ON DELETE CASCADE`).

## Tampilan dan penyimpanan berkas

- `public.profil_toko_publik` adalah **tampilan (view)**, bukan tabel. Tampilan ini memakai `security_barrier` dan hanya menampilkan `nama_toko` dari toko yang profil akunnya memiliki `peran_akses='mitra_toko'`. Tampilan ini tidak memiliki kunci asing tersendiri; datanya berasal dari penggabungan (`join`) tabel `profil_toko` dan `profil_petani`.
- `referensi_diagnosis` dan `penyakit` adalah dua tabel berbeda. Proses pengisian awal dan migrasi menyalin data; `slug_lama` digunakan untuk mencocokkan baris, tetapi tidak ada kunci asing antara kedua tabel tersebut.
- Wadah `sihama-media` adalah bagian dari Supabase Storage, bukan tabel pada skema `public`. Wadah ini bersifat privat; nama folder berkas tetap `reports`, `orders`, dan `products` agar sesuai dengan kebijakan Storage dan berkas yang sudah ada. Folder tersebut diikuti ID pengguna.
