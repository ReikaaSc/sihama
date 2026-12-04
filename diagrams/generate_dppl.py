from __future__ import annotations

from copy import deepcopy
from pathlib import Path
import re
import shutil
import textwrap
import xml.sax.saxutils as saxutils

from docx import Document
from docx.enum.table import WD_CELL_VERTICAL_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.style import WD_STYLE_TYPE
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parent.parent
DIAGRAMS = ROOT / "diagrams"
DOWNLOADS = Path.home() / "Downloads"
TEMPLATE = DOWNLOADS / "DPPL_2026_TRPL.docx"
OUTPUT = ROOT / "hasil_akhir" / "DPPL_SIHAMA_Kelompok6.docx"
ERD_SOURCE = Path.home() / "AppData" / "Roaming" / "Code" / "User" / "workspaceStorage" / "vscode-chat-images" / "image-1796303701995.jpeg"
TODAY = "03-12-2026"
GREEN = "28734A"
DARK = "173F2D"
LIGHT = "EAF3EC"
ORANGE = "F6E8C9"
GRAY = "64736A"
RED = "A73E3A"
FONT_PATH = Path("C:/Windows/Fonts/arial.ttf")


def f(name, desc, typ, nullable="NO", default="-", note=""):
    return (name, desc, typ, nullable, default, note)


TABLES = [
    ("User", "Akun seluruh pengguna SIHAMA beserta peran dan status akun.", "id_user",
     "Email unik; role dan status_akun memakai domain terkontrol.",
     [
         f("id_user", "Identitas akun; contoh USR-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("nama", "Nama lengkap pengguna.", "VARCHAR(120)"),
         f("email", "Alamat email untuk masuk.", "VARCHAR(254)", note="UNIQUE; format email valid"),
         f("password", "Hash kata sandi; kata sandi asli minimal 8 karakter sebelum hash.", "VARCHAR(255)", note="Hash saja; tidak pernah menyimpan teks asli"),
         f("role", "Peran yang menentukan hak akses.", "VARCHAR(20)", note="CHECK: PELAPOR, PENYULUH, MITRA_TOKO, ADMIN"),
         f("no_telepon", "Nomor telepon pengguna.", "VARCHAR(20)", note="Validasi format nomor telepon"),
         f("status_akun", "Status aktivasi/persetujuan akun.", "VARCHAR(10)", default="Ditentukan saat registrasi", note="CHECK: PENDING, ACTIVE, REJECTED"),
         f("tanggal_daftar", "Waktu pendaftaran akun.", "TIMESTAMPTZ", default="CURRENT_TIMESTAMP"),
     ]),
    ("Detail_Penyuluh", "Profil tambahan akun berperan Penyuluh.", "id_detail_penyuluh",
     "id_user unik dan harus menunjuk User dengan role PENYULUH.",
     [
         f("id_detail_penyuluh", "Identitas profil; contoh DPL-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_user", "Akun penyuluh pemilik profil.", "VARCHAR(12)", note="FK User; UNIQUE; role PENYULUH"),
         f("instansi", "Instansi/dinas tempat Penyuluh bertugas.", "VARCHAR(150)"),
         f("no_sertifikasi", "Nomor sertifikasi/NIP Penyuluh.", "VARCHAR(60)", note="UNIQUE"),
     ]),
    ("Detail_Mitra_Toko", "Profil toko obat yang dikelola akun Mitra.", "id_detail_toko",
     "id_user unik dan harus menunjuk User dengan role MITRA_TOKO.",
     [
         f("id_detail_toko", "Identitas toko; contoh STR-001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_user", "Akun pemilik/pengelola toko.", "VARCHAR(12)", note="FK User; UNIQUE; role MITRA_TOKO"),
         f("nama_toko", "Nama toko/perusahaan mitra.", "VARCHAR(150)"),
         f("legalitas", "Nomor atau referensi dokumen izin usaha.", "VARCHAR(255)"),
     ]),
    ("Laporan", "Laporan kondisi tanaman, foto, status, dan keputusan Penyuluh.", "id_laporan",
     "id_user wajib Pelapor; FK peran divalidasi aplikasi; foto wajib.",
     [
         f("id_laporan", "Identitas laporan; contoh LAP-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_user", "Pelapor pembuat laporan.", "VARCHAR(12)", note="FK User; role PELAPOR"),
         f("id_penyuluh", "Penyuluh yang menangani laporan.", "VARCHAR(12)", "YES", "NULL", "FK User; role PENYULUH; diisi saat keputusan disimpan"),
         f("id_penyakit", "Diagnosis akhir Penyuluh.", "VARCHAR(12)", "YES", "NULL", "FK Penyakit_Hama; diisi saat keputusan disimpan"),
         f("foto", "Lokasi berkas foto tanaman.", "VARCHAR(512)", note="Wajib; satu foto per laporan"),
         f("tanggal_lapor", "Waktu laporan dikirim.", "TIMESTAMPTZ", default="CURRENT_TIMESTAMP"),
         f("deskripsi_tambahan", "Deskripsi bebas opsional dari Pelapor.", "TEXT", "YES", "NULL", "Dikosongkan bila gejala diubah sebelum dikirim"),
         f("status", "Status proses laporan.", "VARCHAR(20)", default="DIAJUKAN", note="CHECK: DIAJUKAN, SESI_BERLANGSUNG, SESI_SELESAI"),
         f("catatan_penyuluh", "Saran perawatan/pengendalian dari Penyuluh.", "TEXT", "YES", "NULL", "Wajib saat keputusan disimpan"),
     ]),
    ("Gejala", "Daftar gejala dengan istilah yang mudah dipahami.", "id_gejala",
     "nama_gejala unik; gambar ikon opsional.",
     [
         f("id_gejala", "Identitas gejala; contoh GJL-001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("nama_gejala", "Nama gejala dalam bahasa awam.", "VARCHAR(150)", note="UNIQUE"),
         f("gambar_ikon", "Lokasi gambar referensi gejala.", "VARCHAR(512)", "YES", "NULL", "Opsional"),
     ]),
    ("Penyakit_Hama", "Referensi hama/penyakit untuk pencocokan dan diagnosis.", "id_penyakit",
     "nama_penyakit unik; gejala dan penyakit dihapus hanya bila tidak direferensikan.",
     [
         f("id_penyakit", "Identitas hama/penyakit; contoh OPT-001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("nama_penyakit", "Nama hama atau penyakit.", "VARCHAR(180)", note="UNIQUE"),
         f("deskripsi", "Penjelasan hama/penyakit.", "TEXT"),
         f("cara_penanganan_umum", "Panduan umum penanganan.", "TEXT"),
     ]),
    ("Laporan_Gejala", "Tabel relasi gejala yang dipilih pada laporan.", "id_laporan + id_gejala",
     "PK gabungan; kedua FK harus menunjuk data yang tersedia.",
     [
         f("id_laporan", "Laporan yang memiliki gejala.", "VARCHAR(12)", note="PK gabungan; FK Laporan"),
         f("id_gejala", "Gejala yang dipilih pada laporan.", "VARCHAR(12)", note="PK gabungan; FK Gejala"),
     ]),
    ("Gejala_Penyakit", "Relasi gejala dengan hama/penyakit untuk pencocokan.", "id_gejala + id_penyakit",
     "PK gabungan mencegah relasi duplikat.",
     [
         f("id_gejala", "Gejala khas suatu penyakit/hama.", "VARCHAR(12)", note="PK gabungan; FK Gejala"),
         f("id_penyakit", "Penyakit/hama yang memiliki gejala.", "VARCHAR(12)", note="PK gabungan; FK Penyakit_Hama"),
     ]),
    ("percakapan", "Sesi konsultasi yang terkait dengan satu laporan.", "id_percakapan",
     "id_laporan UNIQUE; paling banyak satu percakapan per laporan.",
     [
         f("id_percakapan", "Identitas sesi; contoh PCK-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_laporan", "Laporan yang dikonsultasikan.", "VARCHAR(12)", note="FK Laporan; UNIQUE"),
         f("status_percakapan", "Status sesi chat.", "VARCHAR(10)", default="AKTIF", note="CHECK: AKTIF, SELESAI"),
         f("tanggal_dibuat", "Waktu record percakapan dibuat.", "TIMESTAMPTZ", default="CURRENT_TIMESTAMP"),
         f("tanggal_dimulai", "Waktu Penyuluh memulai sesi.", "TIMESTAMPTZ", "YES", "NULL"),
         f("tanggal_selesai", "Waktu Penyuluh mengakhiri sesi.", "TIMESTAMPTZ", "YES", "NULL"),
     ]),
    ("pesan", "Pesan teks dari Pelapor atau Penyuluh dalam percakapan.", "id_pesan",
     "Pengirim harus Pelapor pemilik laporan atau Penyuluh penangan; hanya saat sesi AKTIF.",
     [
         f("id_pesan", "Identitas pesan; contoh MSG-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_percakapan", "Percakapan tempat pesan berada.", "VARCHAR(12)", note="FK percakapan"),
         f("id_user", "Pengguna pengirim pesan.", "VARCHAR(12)", note="FK User"),
         f("isi_pesan", "Isi pesan teks; tidak boleh kosong.", "TEXT"),
         f("waktu_kirim", "Waktu pesan dikirim.", "TIMESTAMPTZ", default="CURRENT_TIMESTAMP"),
     ]),
    ("Obat", "Produk obat yang dijual oleh satu Mitra.", "id_obat",
     "id_user harus Mitra Toko Obat; harga positif; stok tidak negatif.",
     [
         f("id_obat", "Identitas obat; contoh OBT-001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_user", "Mitra penjual obat.", "VARCHAR(12)", note="FK User; role MITRA_TOKO"),
         f("nama_obat", "Nama obat pada katalog.", "VARCHAR(180)"),
         f("jenis", "Golongan obat.", "VARCHAR(20)", note="CHECK: INSEKTISIDA, FUNGISIDA, BAKTERISIDA"),
         f("harga", "Harga jual dalam Rupiah.", "NUMERIC(12,2)", note="CHECK: harga > 0"),
         f("stok", "Jumlah stok tersedia.", "INTEGER", note="CHECK: stok >= 0"),
         f("deskripsi", "Deskripsi dan petunjuk pemakaian.", "TEXT"),
         f("foto", "Lokasi foto obat.", "VARCHAR(512)", "YES", "NULL", "Opsional"),
     ]),
    ("Penyakit_Obat", "Relasi rekomendasi obat untuk hama/penyakit.", "id_penyakit + id_obat",
     "PK gabungan; relasi duplikat tidak diizinkan.",
     [
         f("id_penyakit", "Penyakit/hama yang diberi rekomendasi.", "VARCHAR(12)", note="PK gabungan; FK Penyakit_Hama"),
         f("id_obat", "Obat yang direkomendasikan.", "VARCHAR(12)", note="PK gabungan; FK Obat"),
     ]),
    ("Pesanan", "Transaksi pembelian Pelapor; laporan asal opsional.", "id_pesanan",
     "Status pesanan terpisah dari status laporan; nilai lanjutan masih usulan.",
     [
         f("id_pesanan", "Identitas pesanan; contoh ORD-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_user", "Pelapor yang membuat pesanan.", "VARCHAR(12)", note="FK User; role PELAPOR"),
         f("id_laporan", "Laporan asal bila pembelian dari rekomendasi.", "VARCHAR(12)", "YES", "NULL", "FK Laporan; opsional"),
         f("tanggal_pesan", "Waktu checkout.", "TIMESTAMPTZ", default="CURRENT_TIMESTAMP"),
         f("status_pesanan", "Status pemrosesan pesanan.", "VARCHAR(20)", default="DIPESAN", note="[USULAN] DIPROSES, DIKIRIM, SELESAI, DITOLAK; perlu persetujuan tim"),
         f("total_harga", "Total dari seluruh subtotal Detail_Pesanan.", "NUMERIC(12,2)", note="CHECK aplikasi: sama dengan SUM(subtotal)"),
         f("bukti_transfer", "Lokasi berkas bukti transfer.", "VARCHAR(512)", note="Wajib saat checkout; bukan verifikasi bank"),
     ]),
    ("Detail_Pesanan", "Rincian obat, jumlah, dan subtotal suatu pesanan.", "id_detail_pesanan",
     "jumlah minimal 1 dan tidak melebihi stok; subtotal = jumlah x harga saat checkout.",
     [
         f("id_detail_pesanan", "Identitas rincian; contoh DTP-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_pesanan", "Pesanan pemilik rincian.", "VARCHAR(12)", note="FK Pesanan"),
         f("id_obat", "Obat yang dipesan.", "VARCHAR(12)", note="FK Obat"),
         f("jumlah", "Jumlah unit obat.", "INTEGER", note="CHECK: jumlah >= 1; validasi stok"),
         f("subtotal", "Jumlah dikalikan harga saat checkout.", "NUMERIC(12,2)"),
     ]),
    ("Notifikasi", "Riwayat notifikasi dalam aplikasi untuk satu pengguna.", "id_notifikasi",
     "Satu notifikasi ditujukan ke satu akun pengguna.",
     [
         f("id_notifikasi", "Identitas notifikasi; contoh NTF-0001.", "VARCHAR(12)", note="PK; dibuat aplikasi"),
         f("id_user", "Penerima notifikasi.", "VARCHAR(12)", note="FK User"),
         f("pesan", "Isi notifikasi.", "TEXT"),
         f("tanggal", "Waktu notifikasi dibuat.", "TIMESTAMPTZ", default="CURRENT_TIMESTAMP"),
         f("status_baca", "Status keterbacaan.", "VARCHAR(20)", default="BELUM_DIBACA", note="CHECK: BELUM_DIBACA, SUDAH_DIBACA"),
     ]),
]


PROCS = [
    ("001-1", "Memvalidasi kredensial masuk", "Pelapor, Penyuluh, Mitra Toko Obat, Admin", "Email, kata sandi, peran", "Sesi sesuai peran atau pesan penolakan", "Form masuk terbuka", "Sesi aktif hanya untuk akun berstatus ACTIVE", ["Masukkan email dan kata sandi", "Cari User dengan email dan role", "Verifikasi hash kata sandi", "Periksa status_akun dan hak akses"], "IF akun tidak ada atau hash salah THEN tampilkan info1; ELSE IF status bukan ACTIVE THEN tampilkan info2; ELSE buat sesi sesuai role.", "SELECT id_user,nama,password,role,status_akun FROM \"User\" WHERE email=:email AND role=:role;"),
    ("002-1", "Memvalidasi pendaftaran", "Pelapor, Penyuluh, Mitra Toko Obat", "Identitas, email, kata sandi, nomor telepon, data tambahan sesuai peran", "Data tervalidasi atau pesan validasi", "Form pendaftaran terbuka", "Data lengkap dan email belum dipakai", ["Pilih peran", "Validasi format dan bidang wajib", "Periksa duplikasi email", "Validasi data profil tambahan"], "IF bidang wajib kosong OR format tidak valid THEN tampilkan warning1; ELSE periksa email unik dan lanjutkan.", "SELECT id_user FROM \"User\" WHERE email=:email;"),
    ("002-2", "Membuat akun dan profil secara atomik", "Data pendaftaran tervalidasi", "User dan Detail_Penyuluh atau Detail_Mitra_Toko", "Tidak ada akun parsial; Pelapor ACTIVE, Penyuluh/Mitra PENDING", "Pendaftaran lolos validasi", "Satu transaksi berhasil atau seluruhnya dibatalkan", ["Hash kata sandi", "Mulai transaksi", "Simpan User", "Simpan profil sesuai peran", "Commit atau rollback"], "BEGIN; simpan User dengan hash; tetapkan status ACTIVE untuk PELAPOR selain itu PENDING; simpan profil khusus peran; COMMIT; bila gagal ROLLBACK.", "INSERT INTO \"User\" (id_user,nama,email,password,role,no_telepon,status_akun,tanggal_daftar) VALUES (:id_user,:nama,:email,:hash,:role,:telepon,:status,CURRENT_TIMESTAMP);"),
    ("003-1", "Memilih dan memvalidasi foto laporan", "Berkas foto", "Foto yang lolos validasi", "Tipe dan ukuran berkas sesuai batas usulan", "Form laporan terbuka", "Foto valid tersedia di formulir", ["Pilih foto", "Validasi MIME dan ukuran", "Unggah ke penyimpanan berkas"], "IF foto tidak ada THEN warning1; ELSE IF MIME bukan JPG/PNG OR ukuran > 5 MB THEN warning2; ELSE unggah berkas.", "Tidak ada query basis data; simpan referensi berkas setelah upload berhasil."),
    ("003-2", "Memilih gejala dan menampilkan indikasi", "Daftar pilihan gejala opsional", "Gejala terpilih dan hasil indikasi sementara", "Gejala boleh kosong", "Form laporan terbuka", "Pilihan gejala tersedia; indikasi dihitung, tidak disimpan", ["Tampilkan gejala", "Simpan pilihan di state form", "Jalankan pencocokan", "Tampilkan indikasi awal atau tanpa indikasi"], "IF pilihan kosong THEN tampilkan tanpa indikasi; ELSE panggil DPPL.SIHAMA.012-1; tampilkan sebagai indikasi awal bukan diagnosis final.", "SELECT id_penyakit,COUNT(*) AS cocok FROM \"Gejala_Penyakit\" WHERE id_gejala = ANY(:gejala_terpilih) GROUP BY id_penyakit;"),
    ("003-3", "Mengisi deskripsi tambahan", "Teks bebas opsional", "Deskripsi yang akan disimpan bila diisi", "Deskripsi boleh kosong", "Form laporan terbuka", "Deskripsi tersimpan bersama Laporan", ["Masukkan deskripsi", "Validasi panjang wajar", "Simpan pada state formulir"], "Simpan teks apa adanya setelah normalisasi spasi; nilai kosong menjadi NULL.", "Tidak ada query sampai DPPL.SIHAMA.003-5 menyimpan Laporan."),
    ("003-4", "Mengubah pilihan gejala sebelum pengiriman", "Foto dan pilihan gejala sebelumnya", "Foto dan gejala dipertahankan; deskripsi dikosongkan", "Laporan belum dikirim", "Pelapor memilih Ubah gejala", "State formulir kembali ke pemilihan gejala", ["Pertahankan foto", "Pertahankan gejala terpilih", "Kosongkan deskripsi tambahan", "Hitung ulang indikasi"], "Kembali ke pilihan gejala dengan foto dan pilihan tetap; set deskripsi_tambahan := NULL; hitung ulang indikasi.", "Tidak ada query; perubahan hanya pada state form sebelum laporan disimpan."),
    ("003-5", "Mengirim laporan dan gejala secara atomik", "Foto valid, gejala opsional, deskripsi opsional", "Laporan DIAJUKAN, relasi gejala, notifikasi Penyuluh aktif", "Pelapor login dan foto lolos validasi", "Laporan tampil pada riwayat dan antrean Penyuluh", ["Validasi foto wajib", "Mulai transaksi", "Simpan Laporan", "Simpan Laporan_Gejala", "Commit", "Setelah commit, minta Notification Service mengirim per penerima"], "BEGIN; insert Laporan status DIAJUKAN; insert seluruh relasi gejala terpilih; COMMIT; setelah sukses panggil Notification Service. Jika simpan laporan/gejala gagal, ROLLBACK; jika notifikasi gagal, tampilkan kegagalan dan jadwalkan retry tanpa menghapus laporan.", "INSERT INTO \"Laporan\" (id_laporan,id_user,foto,tanggal_lapor,deskripsi_tambahan,status) VALUES (:id_laporan,:id_user,:foto,CURRENT_TIMESTAMP,:deskripsi,'DIAJUKAN');"),
    ("004-1", "Membuka antrean dan detail laporan", "Akun Penyuluh dan filter status", "Laporan DIAJUKAN, foto, gejala, deskripsi, indikasi", "Akun Penyuluh ACTIVE", "Detail laporan siap ditinjau", ["Ambil antrean laporan", "Buka detail terpilih", "Hitung indikasi jika diperlukan"], "Hanya role PENYULUH dapat membaca antrean; indikasi dihitung dari relasi, bukan diambil dari kolom tersimpan.", "SELECT l.* FROM \"Laporan\" l WHERE l.status=:status ORDER BY l.tanggal_lapor ASC;"),
    ("004-2", "Menentukan kesesuaian indikasi", "Indikasi awal dan pilihan Sesuai/Tidak sesuai", "Keputusan antarmuka sementara", "Pilihan hanya muncul jika indikasi tersedia", "Keputusan wajib ada bila indikasi ditemukan", ["Tampilkan indikasi", "Penyuluh memilih keputusan", "Validasi pilihan"], "IF indikasi tersedia AND keputusan belum dipilih THEN warning1; ELSE lanjutkan.", "Tidak ada atribut untuk pilihan ini; hasil ditentukan melalui DPPL.SIHAMA.004-3."),
    ("004-3", "Menetapkan diagnosis akhir", "Indikasi, keputusan, daftar Penyakit_Hama", "id_penyakit diagnosis akhir", "Tanpa indikasi atau keputusan Tidak sesuai mewajibkan diagnosis", "Diagnosis terkait pada Laporan", ["Jika Sesuai gunakan penyakit indikasi", "Jika Tidak sesuai atau tanpa indikasi pilih penyakit", "Pastikan penyakit valid"], "IF indikasi tersedia AND keputusan = SESUAI THEN diagnosis := penyakit indikasi; ELSE wajibkan diagnosis terpilih.", "SELECT id_penyakit FROM \"Penyakit_Hama\" WHERE id_penyakit=:id_penyakit;"),
    ("004-4", "Mengisi saran perawatan", "Teks saran Penyuluh", "catatan_penyuluh tervalidasi", "Saran wajib", "Saran siap disimpan", ["Masukkan saran", "Pastikan tidak kosong", "Tampilkan validasi bila kosong"], "IF trim(saran) = '' THEN warning1; ELSE lanjutkan.", "Tidak ada query terpisah; saran disimpan pada DPPL.SIHAMA.004-5."),
    ("004-5", "Menyimpan keputusan Penyuluh", "id_penyuluh, id_penyakit, saran, id_laporan", "Laporan SESI_BERLANGSUNG dan ikon hasil", "Hanya laporan DIAJUKAN dapat diproses", "Keputusan tercatat dan Pelapor dapat melihatnya", ["Validasi role dan status DIAJUKAN", "Simpan diagnosis dan saran", "Ubah status", "Hitung ikon dari indikasi dan diagnosis", "Kirim notifikasi"], "BEGIN; UPDATE Laporan hanya WHERE status = 'DIAJUKAN'; set id_penyuluh,id_penyakit,catatan_penyuluh,status SESI_BERLANGSUNG; commit; ikon hijau bila sama, merah bila berbeda, netral bila tanpa indikasi.", "UPDATE \"Laporan\" SET id_penyuluh=:id_penyuluh,id_penyakit=:id_penyakit,catatan_penyuluh=:saran,status='SESI_BERLANGSUNG' WHERE id_laporan=:id_laporan AND status='DIAJUKAN';"),
    ("005-1", "Mengelola data gejala dan penyakit", "Data Gejala atau Penyakit_Hama", "Referensi gejala/penyakit terbarui", "Penyuluh login", "Data referensi sah dan bebas duplikasi", ["Pilih tambah, ubah, atau hapus", "Validasi nama dan data wajib", "Cegah penghapusan jika masih direferensikan"], "Pastikan role PENYULUH; validasi unique; gunakan transaksi untuk perubahan terkait; tolak hapus jika FK masih dipakai.", "SELECT id_gejala FROM \"Laporan_Gejala\" WHERE id_gejala=:id_gejala;"),
    ("005-2", "Mengelola relasi dan rekomendasi", "id_gejala, id_penyakit, id_obat", "Relasi Gejala_Penyakit dan Penyakit_Obat", "Penyuluh login; referensi induk tersedia", "Relasi unik tersedia untuk pencocokan/rekomendasi", ["Validasi FK", "Tambah atau hapus relasi", "Cegah kombinasi duplikat"], "Gunakan PK gabungan agar kombinasi hanya tercatat satu kali; perubahan berpengaruh pada hitung indikasi/kartu rekomendasi.", "INSERT INTO \"Gejala_Penyakit\" (id_gejala,id_penyakit) VALUES (:id_gejala,:id_penyakit);"),
    ("006-1", "Menampilkan katalog dan rekomendasi", "Penyakit diagnosis opsional, kata kunci", "Daftar Obat dan penanda rekomendasi", "Pelapor membuka katalog", "Katalog dapat dibuka dari menu atau tombol Lihat Obat", ["Ambil Obat aktif dan stok", "Jika ada laporan, cari relasi rekomendasi", "Tampilkan badge tanpa menyimpan flag"], "Bangkitkan badge dari Penyakit_Obat; jika laporan tidak terkait, tampilkan katalog umum.", "SELECT o.* FROM \"Obat\" o LEFT JOIN \"Penyakit_Obat\" po ON po.id_obat=o.id_obat WHERE (:id_penyakit IS NULL OR po.id_penyakit=:id_penyakit) ORDER BY o.nama_obat;"),
    ("006-2", "Mengelola keranjang sementara", "id_obat dan jumlah", "Subtotal dan total pada state klien", "Keranjang bukan tabel basis data", "Isi keranjang bertahan selama sesi belanja klien", ["Tambah item", "Ubah jumlah atau hapus", "Hitung subtotal jumlah x harga", "Hitung total"], "Tolak jumlah < 1; subtotal dan total dihitung ulang dari harga katalog terkini; keranjang hanya state sementara.", "SELECT id_obat,nama_obat,harga,stok FROM \"Obat\" WHERE id_obat=:id_obat;"),
    ("006-3", "Memvalidasi checkout dan bukti transfer", "Isi keranjang dan berkas bukti transfer", "Checkout valid atau pesan penolakan", "Keranjang tidak kosong; bukti wajib", "Berkas tersedia untuk transaksi", ["Tolak keranjang kosong", "Validasi MIME JPG/PNG dan batas 5 MB [USULAN]", "Unggah bukti transfer", "Periksa kembali stok"], "Jika keranjang kosong, bukti tidak ada, atau stok berubah/tidak cukup, batalkan checkout dan pertahankan isi keranjang untuk koreksi.", "SELECT id_obat,stok,harga,id_user FROM \"Obat\" WHERE id_obat = ANY(:id_obat_array) FOR UPDATE;"),
    ("006-4", "Membuat pesanan per Mitra secara atomik", "Keranjang tervalidasi, bukti transfer", "Pesanan DIPESAN dan Detail_Pesanan; stok berkurang", "Setiap pesanan memiliki minimal satu detail", "Semua pesanan/vendor tersimpan atau seluruh transaksi gagal", ["Kelompokkan keranjang per Mitra [USULAN]", "Mulai transaksi", "Buat Pesanan dan Detail_Pesanan", "Kurangi stok", "Buat notifikasi Mitra", "Commit"], "Per Mitra buat satu Pesanan agar satu status memiliki satu pemilik; simpan semua header/detail dan pengurangan stok dalam satu transaksi; rollback bila stok berubah.", "INSERT INTO \"Detail_Pesanan\" (id_detail_pesanan,id_pesanan,id_obat,jumlah,subtotal) VALUES (:id_detail,:id_pesanan,:id_obat,:jumlah,:subtotal);"),
    ("007-1", "Mengelola obat, harga, dan stok", "Data obat Mitra", "Obat terbuat atau terbarui", "Mitra ACTIVE mengelola obat miliknya", "Harga > 0 dan stok >= 0", ["Validasi kepemilikan", "Validasi jenis/harga/stok", "Simpan atau ubah Obat"], "Tolak update jika Obat.id_user bukan akun Mitra aktif; terapkan CHECK harga > 0 dan stok >= 0.", "UPDATE \"Obat\" SET nama_obat=:nama,jenis=:jenis,harga=:harga,stok=:stok,deskripsi=:deskripsi,foto=:foto WHERE id_obat=:id_obat AND id_user=:id_user;"),
    ("008-1", "Melihat dan memperbarui pesanan masuk", "Akun Mitra, status tujuan", "Detail pesanan dan status terkini", "Mitra hanya melihat pesanan yang berisi obat miliknya", "Status pesanan diperbarui sesuai usulan yang disetujui", ["Daftar pesanan melalui Detail_Pesanan ke Obat", "Buka detail item dan bukti", "Validasi transisi status", "Simpan status dan notifikasi Pelapor"], "Join wajib Detail_Pesanan -> Obat -> Obat.id_user; nilai lanjutan status adalah [USULAN] dan harus disahkan tim.", "SELECT DISTINCT p.* FROM \"Pesanan\" p JOIN \"Detail_Pesanan\" dp ON dp.id_pesanan=p.id_pesanan JOIN \"Obat\" o ON o.id_obat=dp.id_obat WHERE o.id_user=:id_user_mitra;"),
    ("009-1", "Meninjau pendaftaran akun", "Daftar akun PENDING Penyuluh/Mitra", "Detail pendaftar dan keputusan Admin", "Aktor Admin; data tambahan profil tersedia", "Keputusan dapat disimpan", ["Ambil akun PENDING", "Tampilkan User dan profil peran", "Admin pilih setujui atau tolak"], "Pastikan role ADMIN; data pendaftar berasal dari User dan profil terkait.", "SELECT u.*,dp.instansi,dp.no_sertifikasi,dm.nama_toko,dm.legalitas FROM \"User\" u LEFT JOIN \"Detail_Penyuluh\" dp ON dp.id_user=u.id_user LEFT JOIN \"Detail_Mitra_Toko\" dm ON dm.id_user=u.id_user WHERE u.status_akun='PENDING';"),
    ("009-2", "Menyetujui atau menolak akun", "id_user pendaftar, keputusan", "User.status_akun ACTIVE atau REJECTED", "Keputusan hanya untuk akun PENDING", "Akun mendapat status dan notifikasi", ["Validasi Admin", "Perbarui status akun", "Kirim notifikasi kepada pendaftar"], "[USULAN - konfirmasi tim] Admin awal disiapkan melalui seed data dengan kredensial dikelola di luar dokumen. UPDATE bersyarat status PENDING; jika baris tidak berubah, tampilkan konflik dan minta muat ulang.", "UPDATE \"User\" SET status_akun=:status WHERE id_user=:id_user AND status_akun='PENDING';"),
    ("010-1", "Memulai sesi konsultasi", "id_laporan, Penyuluh penangan", "percakapan AKTIF dan pesan pembuka", "Laporan sudah SESI_BERLANGSUNG; hanya Penyuluh penangan", "Satu percakapan untuk laporan", ["Validasi penanganan laporan", "Cek belum ada percakapan", "Buat percakapan AKTIF", "Kirim pesan pembuka dan notifikasi"], "BEGIN; buat percakapan dengan UNIQUE id_laporan; hanya Penyuluh penangan dapat mulai; simpan pesan pembuka; COMMIT.", "INSERT INTO \"percakapan\" (id_percakapan,id_laporan,status_percakapan,tanggal_dibuat,tanggal_dimulai) VALUES (:id_percakapan,:id_laporan,'AKTIF',CURRENT_TIMESTAMP,CURRENT_TIMESTAMP);"),
    ("010-2", "Mengirim pesan teks", "id_percakapan, pengirim, isi_pesan", "pesan tersimpan atau pesan gagal", "Percakapan AKTIF dan pengirim berhak", "Pesan tersedia pada riwayat kedua pihak", ["Validasi isi tidak kosong", "Validasi sesi AKTIF", "Validasi pengirim pemilik laporan/penyuluh", "Simpan pesan"], "Tolak lampiran; tolak pesan bila sesi SELESAI atau pengirim bukan pihak percakapan.", "INSERT INTO \"pesan\" (id_pesan,id_percakapan,id_user,isi_pesan,waktu_kirim) SELECT :id_pesan,:id_percakapan,:id_user,:isi_pesan,CURRENT_TIMESTAMP WHERE EXISTS (SELECT 1 FROM \"percakapan\" c JOIN \"Laporan\" l ON l.id_laporan=c.id_laporan WHERE c.id_percakapan=:id_percakapan AND c.status_percakapan='AKTIF' AND :id_user IN (l.id_user,l.id_penyuluh));"),
    ("010-3", "Mengakhiri sesi konsultasi", "id_percakapan dan pesan penutup", "percakapan SELESAI; Laporan SESI_SELESAI", "Hanya Penyuluh penangan yang dapat menutup", "Riwayat hanya baca; tidak ada pesan baru", ["Validasi Penyuluh penangan", "Mulai transaksi", "Simpan pesan penutup", "Tutup percakapan dan laporan", "Commit"], "Simpan pesan penutup lalu ubah percakapan dan laporan dalam satu transaksi; setelah commit nonaktifkan kolom pesan.", "UPDATE \"percakapan\" SET status_percakapan='SELESAI',tanggal_selesai=CURRENT_TIMESTAMP WHERE id_percakapan=:id_percakapan AND status_percakapan='AKTIF'; UPDATE \"Laporan\" SET status='SESI_SELESAI' WHERE id_laporan=:id_laporan AND status='SESI_BERLANGSUNG';"),
    ("010-4", "Menampilkan kartu rekomendasi obat", "Diagnosis akhir pada Laporan", "Kartu obat rekomendasi pada ruang chat", "Kartu dibangkitkan; tidak disimpan dalam pesan", "Tombol Lihat Obat membuka katalog", ["Baca penyakit diagnosis", "Ambil Penyakit_Obat dan Obat", "Render kartu sebagai komponen", "Navigasi ke katalog"], "[USULAN - konfirmasi tim] Panel rekomendasi dibangkitkan dari Penyakit_Obat berdasarkan Laporan.id_penyakit; tidak membuat row pesan atau atribut baru.", "SELECT o.* FROM \"Penyakit_Obat\" po JOIN \"Obat\" o ON o.id_obat=po.id_obat WHERE po.id_penyakit=:id_penyakit;"),
    ("011-1", "Mencari dan membuka riwayat laporan", "Pelapor dan kata kunci opsional", "Daftar/detail laporan milik Pelapor", "Pelapor login", "Hanya laporan milik akun aktif ditampilkan", ["Ambil laporan berdasarkan id_user", "Terapkan pencarian berparameter", "Buka detail dan hitung indikasi bila perlu"], "Terapkan pembatasan pemilik sebelum mengembalikan hasil; keadaan kosong menampilkan info1; nilai :keyword diikat sebagai %kata_kunci%.", "SELECT id_laporan,foto,tanggal_lapor,deskripsi_tambahan,status,id_penyakit,catatan_penyuluh FROM \"Laporan\" WHERE id_user=:id_user AND (:keyword IS NULL OR id_laporan LIKE :keyword) ORDER BY tanggal_lapor DESC;"),
    ("012-1", "Menghitung indikasi awal", "Daftar id_gejala terpilih", "Penyakit terurut skor dan persentase indikasi", "Hasil dihitung saat diminta, tidak disimpan", "Tanpa gejala/kecocokan: tampilkan tanpa indikasi", ["Ambil relasi gejala-penyakit", "Hitung jumlah kecocokan per penyakit", "Bagi dengan jumlah gejala penyakit", "Urutkan skor, jumlah kecocokan, nama"], "Skor [USULAN] = gejala terpilih yang cocok / seluruh gejala relasi penyakit; minimal satu kecocokan; tie-break nama penyakit alfabetis; bukan diagnosis final.", "SELECT id_penyakit,COUNT(*) AS cocok FROM \"Gejala_Penyakit\" WHERE id_gejala = ANY(:gejala_terpilih) GROUP BY id_penyakit;"),
    ("013-1", "Mengirim notifikasi laporan baru", "Laporan baru dan daftar Penyuluh ACTIVE", "Satu Notifikasi per penerima Penyuluh", "Laporan berhasil disimpan", "Notifikasi tercatat tanpa menggagalkan laporan", ["Ambil Penyuluh ACTIVE", "Buat satu notifikasi per akun", "Catat kegagalan agar dapat dicoba ulang"], "Pengiriman satu row per penerima adalah [USULAN] karena Notifikasi.id_user hanya menunjuk satu akun.", "INSERT INTO \"Notifikasi\" (id_notifikasi,id_user,pesan,tanggal,status_baca) VALUES (:id_notifikasi,:id_user,:pesan,CURRENT_TIMESTAMP,'BELUM_DIBACA');"),
    ("013-2", "Memberi tahu Pelapor atas keputusan", "id_user Pelapor dan peristiwa keputusan", "Notifikasi keputusan/sesi", "Keputusan berhasil disimpan", "Pelapor mendapat notifikasi in-app", ["Tentukan Pelapor pemilik laporan", "Buat notifikasi", "Tautkan ke detail laporan"], "Notifikasi dibuat setelah transaksi keputusan berhasil; kegagalan kanal tidak membatalkan keputusan.", "INSERT INTO \"Notifikasi\" (id_notifikasi,id_user,pesan,tanggal,status_baca) VALUES (:id_notifikasi,:id_user,:pesan,CURRENT_TIMESTAMP,'BELUM_DIBACA');"),
    ("013-3", "Memberi tahu Mitra dan Pelapor tentang pesanan", "Pesanan dan Mitra terkait", "Notifikasi pesanan baru/status", "Pesanan atau status berhasil disimpan", "Penerima ditentukan melalui item pesanan", ["Ambil Mitra dari join detail-obat", "Kirim notifikasi satu per Mitra", "Kirim notifikasi status ke Pelapor"], "Gunakan join Detail_Pesanan -> Obat; tidak menambah FK Mitra pada Pesanan.", "SELECT DISTINCT o.id_user FROM \"Detail_Pesanan\" dp JOIN \"Obat\" o ON o.id_obat=dp.id_obat WHERE dp.id_pesanan=:id_pesanan;"),
]

_ACTOR_BY_FUNCTION = {
    "003": "Pelapor",
    "004": "Penyuluh",
    "005": "Penyuluh",
    "006": "Pelapor",
    "007": "Mitra Toko Obat",
    "008": "Mitra Toko Obat",
    "009": "Admin",
    "010": "Pelapor dan Penyuluh",
    "011": "Pelapor",
    "012": "Sistem, dipicu Pelapor",
    "013": "Sistem",
}
PROCS = [
    proc if len(proc) == 10 else
    (proc[0], proc[1], _ACTOR_BY_FUNCTION[proc[0].split("-")[0]], *proc[2:])
    for proc in PROCS
]
if any(len(proc) != 10 for proc in PROCS):
    raise ValueError("Procedure definitions must contain ten fields.")


SCREEN_DATA = [
    ("S01","Masuk ke Sistem","Semua peran","DPPL.SIHAMA.001-1",["Email","Kata sandi","Peran"],["Masuk","Daftar"],"Validasi role/status akun; akun PENDING atau REJECTED ditolak dengan status yang jelas."),
    ("S02","Pendaftaran Akun","Pelapor, Penyuluh, Mitra Toko Obat","DPPL.SIHAMA.002-1, 002-2",["Nama","Email","Kata sandi","Nomor telepon","Data profil sesuai peran"],["Daftar","Kembali"],"Pelapor ACTIVE; Penyuluh/Mitra PENDING; simpan User dan profil dalam satu transaksi."),
    ("S03","Beranda Pelapor","Pelapor","DPPL.SIHAMA.011-1",["Ringkasan laporan","Notifikasi"],["Buat laporan","Riwayat","Toko","Profil"],"Navigasi ke laporan, riwayat, katalog, dan notifikasi."),
    ("S04","Buat Laporan","Pelapor","DPPL.SIHAMA.003-1 s.d. 003-5",["Foto wajib","Gejala opsional","Indikasi awal (bukan diagnosis final)","Deskripsi tambahan opsional"],["Pilih foto","Ubah gejala","Kirim laporan"],"Foto wajib; gejala/deskripsi opsional; Ubah gejala mempertahankan foto/gejala dan mengosongkan deskripsi."),
    ("S05","Riwayat Laporan","Pelapor","DPPL.SIHAMA.011-1",["Kata kunci","Daftar laporan","Status"],["Cari","Buka detail"],"Pencarian hanya pada laporan milik Pelapor yang login."),
    ("S06","Detail Laporan","Pelapor","DPPL.SIHAMA.011-1, 012-1",["Foto","Gejala","Indikasi/diagnosis","Saran","Status"],["Lihat chat","Lihat obat"],"Indikasi selalu berlabel bukan diagnosis final."),
    ("S07","Ubah Gejala","Pelapor","DPPL.SIHAMA.003-4",["Foto dipertahankan","Gejala terpilih"],["Simpan gejala","Kembali"],"Deskripsi tambahan dikosongkan; indikasi dihitung ulang sebelum pengiriman."),
    ("S08","Katalog Obat","Pelapor","DPPL.SIHAMA.006-1",["Cari obat","Daftar produk","Badge rekomendasi","Harga/stok"],["Tambah ke keranjang","Buka keranjang"],"Badge berasal dari Penyakit_Obat; pembelian opsional."),
    ("S09","Detail Pesanan Pelapor","Pelapor","DPPL.SIHAMA.008-1",["Nomor pesanan","Item","Subtotal/total","Status"],["Lihat bukti","Kembali"],"Status pesanan terpisah dari status laporan."),
    ("S10","Notifikasi","Semua peran","DPPL.SIHAMA.013-1 s.d. 013-3",["Daftar notifikasi","Status baca"],["Buka konteks","Tandai dibaca"],"Satu notifikasi ditujukan kepada satu pengguna."),
    ("S11","Profil","Semua peran","DPPL.SIHAMA.001-1",["Identitas akun","Peran","Status akun"],["Edit profil","Keluar"],"Aksi dibatasi sesuai peran."),
    ("S12","Laporan Masuk","Penyuluh","DPPL.SIHAMA.004-1",["Filter status","Daftar laporan DIAJUKAN"],["Buka tinjauan"],"Hanya Penyuluh ACTIVE yang dapat membuka antrean."),
    ("S13","Tinjau dan Diagnosis","Penyuluh","DPPL.SIHAMA.004-1 s.d. 004-5",["Foto","Gejala","Indikasi","Sesuai/Tidak sesuai bila ada indikasi","Diagnosis bila perlu","Saran wajib"],["Simpan keputusan","Mulai sesi"],"Ikon hijau/sama, merah/berbeda, netral/tanpa indikasi."),
    ("S14","Basis Data Gejala-Penyakit","Penyuluh","DPPL.SIHAMA.005-1, 005-2",["Gejala","Penyakit","Relasi"],["Tambah","Ubah","Hapus"],"Cegah duplikasi dan menolak hapus data yang masih direferensikan."),
    ("S15","Form Basis Data","Penyuluh","DPPL.SIHAMA.005-1, 005-2",["Nama","Deskripsi","Relasi gejala/penyakit"],["Simpan","Batal"],"Validasi data dan relasi dalam transaksi bila beberapa tabel berubah."),
    ("S16","Daftar Percakapan","Pelapor, Penyuluh","DPPL.SIHAMA.010-1",["Laporan terkait","Status percakapan","Pratinjau pesan"],["Buka ruang chat"],"Hanya ada paling banyak satu percakapan per laporan."),
    ("S17","Ruang Chat","Pelapor, Penyuluh","DPPL.SIHAMA.010-1 s.d. 010-4",["Riwayat pesan teks","Kartu rekomendasi","Input pesan"],["Kirim pesan","Lihat obat","Akhiri sesi (Penyuluh)"],"Input Pelapor nonaktif sebelum sesi dan setelah selesai; hanya Penyuluh memulai/mengakhiri."),
    ("S18","Pesanan Masuk Mitra","Mitra Toko Obat","DPPL.SIHAMA.008-1",["Daftar pesanan milik Mitra","Status"],["Buka detail"],"Cari pesanan melalui Detail_Pesanan ke Obat.id_user."),
    ("S19","Detail Pesanan Mitra","Mitra Toko Obat","DPPL.SIHAMA.008-1",["Item milik Mitra","Bukti transfer","Status"],["Perbarui status"],"Aturan lintas Mitra disesuaikan dengan usulan checkout terpisah per Mitra."),
    ("S20","Produk Mitra","Mitra Toko Obat","DPPL.SIHAMA.007-1",["Daftar obat","Harga","Stok"],["Tambah produk","Ubah produk"],"Harga > 0; stok >= 0."),
    ("S21","Form Produk","Mitra Toko Obat","DPPL.SIHAMA.007-1",["Nama","Jenis","Harga","Stok","Deskripsi","Foto opsional"],["Simpan","Batal"],"Validasi domain jenis, harga, dan stok."),
    ("S22","Antrean Persetujuan Akun","Admin","DPPL.SIHAMA.009-1",["Pendaftar PENDING","Role","Tanggal daftar"],["Buka detail"],"[USULAN] Layar Admin tambahan; tidak tersedia pada prototype yang ditinjau."),
    ("S23","Detail Pendaftar","Admin","DPPL.SIHAMA.009-1, 009-2",["Identitas","Profil Penyuluh/Mitra","Dokumen legalitas"],["Setujui","Tolak"],"Admin menetapkan status_akun ACTIVE atau REJECTED."),
    ("S24","Keranjang","Pelapor","DPPL.SIHAMA.006-2",["Item","Jumlah","Subtotal","Total"],["Ubah jumlah","Hapus","Checkout"],"State sementara klien; belum menjadi tabel persisten."),
    ("S25","Checkout","Pelapor","DPPL.SIHAMA.006-3, 006-4",["Ringkasan pesanan","Alamat/kontak bila diperlukan","Bukti transfer wajib"],["Pilih bukti","Konfirmasi"],"Validasi bukti transfer; buat pesanan per Mitra sebagai [USULAN]."),
    ("S26","Konfirmasi Pesanan","Pelapor","DPPL.SIHAMA.006-4",["Ringkasan","Nomor pesanan","Status DIPESAN"],["Lihat pesanan","Kembali ke toko"],"Tampil hanya setelah transaksi checkout berhasil."),
    ("S27","Mulai Sesi Chat","Penyuluh","DPPL.SIHAMA.010-1",["Laporan terverifikasi","Ringkasan keputusan"],["Mulai sesi","Batal"],"Dialog/layar konfirmasi tambahan; satu sesi per laporan."),
]


def make_code(name):
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")


def font(size, bold=False):
    path = Path("C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf")
    try:
        return ImageFont.truetype(str(path), size)
    except OSError:
        return ImageFont.load_default()


def save_svg(stem, title, lines, width=1600, height=900):
    safe_title = saxutils.escape(title)
    y = 110
    content = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
               '<rect width="100%" height="100%" fill="#ffffff"/>',
               f'<text x="50" y="65" font-family="Arial" font-size="32" font-weight="bold" fill="#173F2D">{safe_title}</text>']
    card_h = min(90, max(44, (height - 150) // max(1, len(lines))))
    for line in lines:
        content.append(f'<rect x="55" y="{y-30}" width="{width-110}" height="{card_h}" rx="14" fill="#EAF3EC" stroke="#28734A" stroke-width="2"/>')
        content.append(f'<text x="75" y="{y+2}" font-family="Arial" font-size="20" fill="#22352B">{saxutils.escape(line[:110])}</text>')
        y += card_h + 10
    content.append("</svg>")
    (DIAGRAMS / f"{stem}.svg").write_text("\n".join(content), encoding="utf-8")


def render_wireframe(stem, screen):
    sid, title, actor, code, fields, buttons, behavior = screen
    w, h = 1600, 2300
    im = Image.new("RGB", (w, h), "#f4f7f5")
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((70, 45, 1530, 2255), radius=75, fill="#ffffff", outline="#263c30", width=10)
    d.rounded_rectangle((100, 80, 1500, 205), radius=38, fill=f"#{DARK}")
    d.text((150, 115), f"SIHAMA  |  {sid}", fill="white", font=font(44, True))
    d.text((125, 250), title, fill=f"#{DARK}", font=font(52, True))
    d.text((125, 325), f"Pengguna: {actor}", fill=f"#{GRAY}", font=font(30))
    y = 420
    d.rounded_rectangle((110, y, 1490, y + 370), radius=28, fill="#eaf3ec", outline="#8eaa96", width=4)
    d.text((150, y + 35), "Konten utama", fill=f"#{DARK}", font=font(34, True))
    for index, label in enumerate(fields[:5]):
        yy = y + 100 + index * 52
        d.text((160, yy), f"[F{index+1:02d}] {label}", fill="#263c30", font=font(28))
        d.line((160, yy + 40, 1420, yy + 40), fill="#aebdb2", width=2)
    y += 430
    d.text((125, y), "Data dan tindakan", fill=f"#{DARK}", font=font(34, True))
    for index, label in enumerate(fields[5:]):
        yy = y + 70 + index * 52
        d.text((160, yy), f"[F{index+6:02d}] {label}", fill="#263c30", font=font(26))
    y += 90 + min(5, len(fields[5:])) * 52
    d.rounded_rectangle((110, y, 1490, y + 240), radius=26, fill="#fbfcfb", outline="#b9c9bd", width=3)
    d.text((150, y + 25), behavior[:130], fill="#263c30", font=font(26))
    y += 290
    d.text((125, y), "Percabangan:", fill=f"#{DARK}", font=font(28, True))
    d.text((125, y + 46), "Kembali / batal  ->  layar sebelumnya", fill="#263c30", font=font(26))
    bx = 125
    for i, label in enumerate(buttons[:3]):
        bw = 400
        d.rounded_rectangle((bx, h - 300, bx + bw, h - 190), radius=28,
                            fill=f"#{GREEN}" if i == 0 else "#eaf3ec", outline=f"#{GREEN}", width=3)
        d.text((bx + 20, h - 263), f"[B{i+1:02d}] {label}", fill="white" if i == 0 else f"#{DARK}", font=font(24, True))
        bx += bw + 40
    labels = [title, actor, code] + fields + buttons + [behavior]
    save_svg(stem, f"{sid} - {title}", labels, width=w, height=h)
    im.save(DIAGRAMS / f"{stem}.png", dpi=(200, 200))


def render_message(stem, screen):
    sid, title, actor, code, fields, buttons, behavior = screen
    message_id = f"warning{sid[1:]}"
    w, h = 1600, 900
    im = Image.new("RGB", (w, h), "#eef3ef")
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((150, 100, 1450, 800), radius=48, fill="white", outline="#8da594", width=5)
    d.ellipse((230, 190, 350, 310), fill="#fbe8e6", outline=f"#{RED}", width=4)
    d.text((270, 202), "!", fill=f"#{RED}", font=font(76, True))
    d.text((400, 190), f"{message_id} - Pesan untuk {sid}", fill=f"#{DARK}", font=font(44, True))
    d.text((400, 270), f"{title}: periksa data dan hak akses sebelum melanjutkan.", fill="#263c30", font=font(30))
    d.text((400, 335), "Proses tidak berhasil bila data wajib belum lengkap atau tidak sah.", fill="#526359", font=font(27))
    d.rounded_rectangle((1040, 640, 1340, 740), radius=25, fill=f"#{GREEN}")
    d.text((1130, 670), "OK", fill="white", font=font(32, True))
    save_svg(stem, f"Pesan layar {sid}", [message_id, title, behavior, "Validasi: foto wajib / hak akses / data wajib sesuai fungsi."], width=w, height=h)
    im.save(DIAGRAMS / f"{stem}.png", dpi=(200, 200))


def render_activity(proc, stem):
    code, title, actor, inputs, output, initial, final, steps, pseudo, query = proc
    w, h = 1600, 950
    im = Image.new("RGB", (w, h), "white")
    d = ImageDraw.Draw(im)
    d.text((60, 35), f"{code} - {title}", fill=f"#{DARK}", font=font(36, True))
    n = min(5, max(3, len(steps)))
    left, top, boxw, boxh = 220, 150, 1160, 100
    d.ellipse((720, 105, 880, 165), fill=f"#{DARK}")
    prev_y = 165
    for idx, step in enumerate(steps[:n]):
        y = top + idx * 140
        d.line((800, prev_y, 800, y), fill="#435b4c", width=5)
        d.polygon([(790, y-12),(810,y-12),(800,y)], fill="#435b4c")
        if idx == 1 and any(x in step.lower() for x in ["validasi", "periksa", "cek", "tombol", "jika"]):
            points = [(800,y),(boxw/2+800,y+boxh/2),(800,y+boxh),(800-boxw/2,y+boxh/2)]
            d.polygon(points, fill=f"#{ORANGE}", outline="#9f7730")
            d.text((470, y+28), f"{idx+1}. {step[:62]}", fill="#382c17", font=font(25, True))
        else:
            d.rounded_rectangle((left, y, left+boxw, y+boxh), radius=24, fill=f"#{LIGHT}", outline=f"#{GREEN}", width=4)
            d.text((left+30, y+30), f"{idx+1}. {step[:100]}", fill=f"#{DARK}", font=font(28))
        prev_y = y + boxh
    end_y = top + n * 140
    d.line((800, prev_y, 800, end_y), fill="#435b4c", width=5)
    d.ellipse((720, end_y, 880, end_y+60), fill=f"#{GREEN}")
    d.text((930, end_y+15), "Selesai: " + final[:70], fill="#263c30", font=font(23))
    save_svg(stem, f"Activity {code} - {title}", [initial, *steps[:n], final], width=w, height=h)
    im.save(DIAGRAMS / f"{stem}.png", dpi=(200, 200))


def render_topology():
    stem, w, h = "topologi_jaringan", 1800, 1000
    im = Image.new("RGB", (w, h), "white")
    d = ImageDraw.Draw(im)
    d.text((70, 35), "Topologi deployment logis SIHAMA", fill=f"#{DARK}", font=font(42, True))
    boxes = [
        (70,180,430,370,"Client Mobile","Flutter / Dart\nHTTPS"),
        (600,180,990,370,"Layanan Aplikasi","Auth, laporan, chat,\nkatalog, notifikasi"),
        (1200,110,1680,330,"DB Relasional","Supabase PostgreSQL\n15 tabel [USULAN]"),
        (1200,440,1680,650,"Penyimpanan Berkas","Foto laporan, foto obat,\nbukti transfer"),
        (600,570,990,780,"Notifikasi In-App","Tabel Notifikasi\nstatus baca"),
        (70,570,430,780,"Aktor","Pelapor, Penyuluh,\nMitra, Admin"),
    ]
    for x1,y1,x2,y2,title,body in boxes:
        d.rounded_rectangle((x1,y1,x2,y2), radius=28, fill=f"#{LIGHT}", outline=f"#{GREEN}", width=5)
        d.text((x1+25,y1+25),title,fill=f"#{DARK}",font=font(30,True))
        for j,line in enumerate(body.split("\n")):
            d.text((x1+25,y1+80+j*42),line,fill="#283b30",font=font(24))
    def arrow(a,b):
        d.line([a,b], fill="#45584c", width=6)
        import math
        angle=math.atan2(b[1]-a[1],b[0]-a[0])
        points=[b,(b[0]-24*math.cos(angle-0.5),b[1]-24*math.sin(angle-0.5)),(b[0]-24*math.cos(angle+0.5),b[1]-24*math.sin(angle+0.5))]
        d.polygon(points,fill="#45584c")
    arrow((430,275),(600,275)); arrow((990,240),(1200,220)); arrow((990,330),(1200,520))
    arrow((800,370),(800,570)); arrow((430,670),(600,670))
    save_svg(stem,"Topologi deployment SIHAMA",["Client mobile - HTTPS - layanan aplikasi","Layanan aplikasi membaca/menulis 15 tabel PostgreSQL [USULAN]","Penyimpanan berkas terpisah","Notifikasi dalam aplikasi"],w,h)
    im.save(DIAGRAMS/f"{stem}.png",dpi=(200,200))


def render_structure():
    stem,w,h="structure_chart",2400,1700
    im=Image.new("RGB",(w,h),"white"); d=ImageDraw.Draw(im)
    d.text((70,30),"Structure chart SIHAMA",fill=f"#{DARK}",font=font(48,True))
    root=(950,110,1450,210)
    d.rounded_rectangle(root,radius=18,fill=f"#{DARK}")
    d.text((1090,140),"SIHAMA",fill="white",font=font(38,True))
    modules=[
        ("Auth & Account","001, 002, 009"),("Report Management","003, 011"),
        ("Initial Indication Engine","012"),("Expert Verification","004"),
        ("Consultation Chat","010"),("Knowledge Base","005"),
        ("Catalog & Order","006"),("Partner Store Management","007, 008"),
        ("Notification Service","013"),("Database & File Storage","cross-cutting"),
    ]
    cols=5
    xgap=450; y1=390
    for i,(name,codes) in enumerate(modules):
        row=i//cols; col=i%cols
        x=60+col*xgap; y=y1+row*610
        d.line((1200,210,(x+190),y),fill="#62766a",width=4)
        d.rounded_rectangle((x,y,x+390,y+130),radius=18,fill=f"#{LIGHT}",outline=f"#{GREEN}",width=4)
        for j,line in enumerate(textwrap.wrap(name,22)):
            d.text((x+15,y+20+j*34),line,fill=f"#{DARK}",font=font(25,True))
        d.text((x+20,y+94),codes,fill=f"#{GRAY}",font=font(22))
        if codes=="cross-cutting": continue
        for k,proc in enumerate([p for p in PROCS if p[0].split("-")[0] in codes]):
            yy=y+175+k*72
            d.line((x+195,y+130,x+195,yy),fill="#77877c",width=2)
            d.rounded_rectangle((x+35,yy,x+355,yy+58),radius=12,fill="#fff",outline="#9aab9e",width=2)
            d.text((x+50,yy+13),f"{proc[0]} {proc[1][:20]}",fill="#263c30",font=font(18))
    save_svg(stem,"Structure chart SIHAMA",[f"{name}: {codes}" for name,codes in modules],w,h)
    im.save(DIAGRAMS/f"{stem}.png",dpi=(200,200))


def prepare_diagrams():
    DIAGRAMS.mkdir(exist_ok=True)
    render_topology()
    render_structure()
    if not ERD_SOURCE.exists():
        raise FileNotFoundError(f"ERD source not found: {ERD_SOURCE}")
    shutil.copy2(ERD_SOURCE, DIAGRAMS/"erd_sihama_15_tabel.jpeg")
    erd=Image.open(ERD_SOURCE).convert("RGB")
    erd.save(DIAGRAMS/"erd_sihama_15_tabel.png",dpi=(200,200))
    for screen in SCREEN_DATA:
        sid=screen[0]
        render_wireframe(f"wireframe_{sid.lower()}",screen)
        render_message(f"pesan_{sid.lower()}",screen)
    for proc in PROCS:
        render_activity(proc,f"activity_{proc[0].replace('-','_')}")


def shade(cell, fill):
    tc_pr=cell._tc.get_or_add_tcPr()
    shd=tc_pr.find(qn("w:shd"))
    if shd is None:
        shd=OxmlElement("w:shd"); tc_pr.append(shd)
    shd.set(qn("w:fill"),fill)


def set_cell_text(cell, text, bold=False, color=None, size=9):
    cell.text=""
    p=cell.paragraphs[0]
    p.paragraph_format.space_after=Pt(0)
    for line_i,line in enumerate(str(text).split("\n")):
        if line_i: p.add_run().add_break()
        r=p.add_run(line)
        r.bold=bold; r.font.size=Pt(size)
        if color: r.font.color.rgb=RGBColor.from_string(color)
    cell.vertical_alignment=WD_CELL_VERTICAL_ALIGNMENT.CENTER


def set_cell_runs(cell, parts):
    cell.text=""
    p=cell.paragraphs[0]
    p.paragraph_format.space_after=Pt(0)
    for text,bold,italic in parts:
        r=p.add_run(text); r.bold=bold; r.italic=italic; r.font.size=Pt(9)
    cell.vertical_alignment=WD_CELL_VERTICAL_ALIGNMENT.CENTER


def add_caption(doc, label, title, counter):
    p=doc.add_paragraph(style="Caption")
    p.paragraph_format.keep_with_next=True
    p.alignment=WD_ALIGN_PARAGRAPH.CENTER
    p.add_run(label+" ")
    field=OxmlElement("w:fldSimple")
    field.set(qn("w:instr"),f" SEQ {label} \\* ARABIC ")
    run=OxmlElement("w:r"); txt=OxmlElement("w:t"); txt.text=str(counter)
    run.append(txt); field.append(run); p._p.append(field)
    p.add_run("  "+title)
    return p


TABLE_COUNTER=0
FIGURE_COUNTER=0


def add_table(doc, headers, rows, title, widths=None):
    global TABLE_COUNTER
    TABLE_COUNTER+=1
    add_caption(doc,"Tabel",title,TABLE_COUNTER)
    table=doc.add_table(rows=1,cols=len(headers))
    table.style="Normal Table"
    table.autofit=True
    for i,h in enumerate(headers):
        set_cell_text(table.rows[0].cells[i],h,True,"FFFFFF",8)
        shade(table.rows[0].cells[i],GREEN)
    tr_pr=table.rows[0]._tr.get_or_add_trPr()
    repeat=OxmlElement("w:tblHeader"); repeat.set(qn("w:val"),"true"); tr_pr.append(repeat)
    for row in rows:
        cells=table.add_row().cells
        for i,value in enumerate(row):
            set_cell_text(cells[i],value,size=8)
        cant=OxmlElement("w:cantSplit"); table.rows[-1]._tr.get_or_add_trPr().append(cant)
    if widths:
        for row in table.rows:
            for idx,width in enumerate(widths):
                row.cells[idx].width=Inches(width)
    doc.add_paragraph()
    return table


def add_figure(doc, stem, caption, width=6.2):
    global FIGURE_COUNTER
    FIGURE_COUNTER+=1
    p=doc.add_paragraph()
    p.alignment=WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.keep_with_next=True
    p.add_run().add_picture(str(DIAGRAMS/f"{stem}.png"),width=Inches(width))
    add_caption(doc,"Gambar",caption,FIGURE_COUNTER)


def add_field(doc, instruction, fallback=""):
    p=doc.add_paragraph()
    p.paragraph_format.space_after=Pt(6)
    field=OxmlElement("w:fldSimple"); field.set(qn("w:instr"),instruction)
    if fallback:
        r=OxmlElement("w:r"); t=OxmlElement("w:t"); t.text=fallback; r.append(t); field.append(r)
    p._p.append(field)
    return p


def add_body(doc,text,style=None):
    p=doc.add_paragraph(style=style)
    p.paragraph_format.space_after=Pt(6)
    p.add_run(text)
    return p


def add_proposed(doc,text):
    p=doc.add_paragraph()
    p.paragraph_format.space_after=Pt(6)
    r=p.add_run(text); r.font.highlight_color=7
    return p


def set_repeat_header(row):
    tr_pr=row._tr.get_or_add_trPr()
    rep=OxmlElement("w:tblHeader"); rep.set(qn("w:val"),"true"); tr_pr.append(rep)


def build_document():
    global TABLE_COUNTER, FIGURE_COUNTER
    TABLE_COUNTER=0; FIGURE_COUNTER=0
    doc=Document(TEMPLATE)
    if "Caption" not in doc.styles:
        caption_style=doc.styles.add_style("Caption",WD_STYLE_TYPE.PARAGRAPH)
        caption_style.base_style=doc.styles["Normal"]
        caption_style.font.size=Pt(9)
        caption_style.font.italic=True
    body=doc._element.body
    children=list(body)
    boundary=None
    for i,child in enumerate(children):
        if child.tag==qn("w:p") and child.xpath("./w:pPr/w:sectPr"):
            boundary=i
            break
    if boundary is None:
        raise RuntimeError("Template section boundary was not found.")
    for child in list(body)[boundary+1:]:
        if child.tag!=qn("w:sectPr"):
            body.remove(child)
    for p in doc.paragraphs:
        if "<Nama Perangkat Lunak>" in p.text or p.text.strip()=="<Nama Perangkat Lunak>":
            p.text=p.text.replace("<Nama Perangkat Lunak>","SIHAMA (Sistem Informasi Hama dan Penyakit Tanaman)")
        if "<1.0>" in p.text:
            p.text=p.text.replace("<1.0>","1.0")
        if "<Tanggal Dokumen>" in p.text:
            p.text=p.text.replace("<Tanggal Dokumen>",TODAY)
    cover=doc.tables[0]
    cover_rows=[
        ("Kelas / Kelompok","Kelas A / Kelompok 6"),
        ("Mata Kuliah","Rekayasa Kebutuhan Perangkat Lunak (RKPL)"),
        ("Anggota (Nama - NIM)","Natasha Umaiza - J0403251046\nDede Risma Komalasari - J0403251049\nMufidah Ziyanisa - J0403251014\nAhmad Abian Hakim - J0403251069\nRheika Muhammad Dzikrulhakim - J0403251068"),
        ("Dosen Pengampu","[USULAN - konfirmasi tim] Nama dosen belum dicantumkan pada sumber."),
    ]
    for i,(key,value) in enumerate(cover_rows):
        set_cell_text(cover.rows[i].cells[0],key,bold=True,size=10)
        set_cell_text(cover.rows[i].cells[1],value,size=9)
        if "[USULAN" in value: shade(cover.rows[i].cells[1],"FFF2CC")
    section=doc.sections[-1]
    hp=section.header.paragraphs[0]; hp.clear()
    hp.alignment=WD_ALIGN_PARAGRAPH.CENTER
    hp.add_run("DPPL  |  SIHAMA  |  Versi 1.0").font.size=Pt(8)
    fp=section.footer.paragraphs[0]; fp.clear()
    fp.alignment=WD_ALIGN_PARAGRAPH.CENTER
    fp.add_run("Program Studi TRPL - Sekolah Vokasi IPB - 2026    Halaman ").font.size=Pt(8)
    fld=OxmlElement("w:fldSimple"); fld.set(qn("w:instr")," PAGE ")
    r=OxmlElement("w:r"); t=OxmlElement("w:t"); t.text="2"; r.append(t); fld.append(r); fp._p.append(fld)
    settings=doc.settings._element
    update=OxmlElement("w:updateFields"); update.set(qn("w:val"),"true"); settings.append(update)

    doc.add_heading("Riwayat Revisi Dokumen",level=1)
    add_table(doc,["Versi","Tanggal","Penyusun","Deskripsi Perubahan"],[
        ("1.0",TODAY,"Kelompok 6","Dokumen awal DPPL SIHAMA berdasarkan SRS dan Dokumen Analisis M2 revisi ERD 30 November 2026.")
    ],"Riwayat revisi")
    doc.add_page_break()
    doc.add_heading("Daftar Isi",level=1)
    add_field(doc,'TOC \\o "1-3" \\h \\z \\u',"Perbarui field daftar isi di Word untuk menampilkan nomor halaman.")
    doc.add_page_break()
    doc.add_heading("Daftar Tabel",level=1)
    add_field(doc,'TOC \\h \\z \\c "Tabel"',"Perbarui field daftar tabel di Word.")
    doc.add_page_break()
    doc.add_heading("Daftar Gambar",level=1)
    add_field(doc,'TOC \\h \\z \\c "Gambar"',"Perbarui field daftar gambar di Word.")

    doc.add_page_break()
    doc.add_heading("1   Pendahuluan",level=1)
    doc.add_heading("1.1   Tujuan Penulisan Dokumen",level=2)
    add_body(doc,"Dokumen Perancangan Perangkat Lunak (DPPL) ini menjadi panduan dan acuan teknis implementasi Sistem Informasi Hama dan Penyakit Tanaman (SIHAMA). Dokumen ditujukan kepada pengembang, perancang, penguji/QA, dosen, dan pihak yang meninjau rancangan sistem.")
    doc.add_heading("1.2   Lingkup Masalah",level=2)
    add_body(doc,"SIHAMA adalah aplikasi mobile untuk membantu Pelapor mengirim foto kondisi tanaman, memilih gejala secara opsional, memperoleh indikasi awal, serta menerima verifikasi dan saran dari Penyuluh. Sistem juga menyediakan konsultasi teks yang dikendalikan Penyuluh, pencarian riwayat, katalog obat, dan pembelian opsional melalui Mitra Toko Obat. Aplikasi membantu membuat laporan lebih terstruktur dan mudah ditelusuri. SIHAMA tidak menyediakan diagnosis otomatis pengganti Penyuluh, konsultasi video/telepon, payment gateway, pelacakan kurir, atau sensor pertanian.")
    doc.add_heading("1.3   Definisi dan Istilah",level=2)
    glossary=[
        ("API","Application Programming Interface; antarmuka komunikasi antarkomponen perangkat lunak."),
        ("Basis data relasional","Penyimpanan terstruktur yang menghubungkan tabel melalui primary key dan foreign key."),
        ("DBMS","Database Management System; perangkat lunak untuk membuat dan mengelola basis data."),
        ("DPPL","Dokumen Perancangan Perangkat Lunak; acuan teknis rancangan implementasi."),
        ("ERD","Entity Relationship Diagram; diagram entitas, atribut, dan relasi data."),
        ("FK","Foreign Key; atribut yang merujuk primary key tabel lain."),
        ("Hash","Representasi satu arah untuk menyimpan kata sandi tanpa menyimpan teks aslinya."),
        ("Indikasi awal","Hasil pencocokan gejala yang dihitung saat dibutuhkan; bukan diagnosis final dan tidak disimpan sebagai entitas."),
        ("PK","Primary Key; atribut pengenal unik untuk baris tabel."),
        ("Prepared statement","Query dengan parameter terikat, bukan penggabungan string masukan."),
        ("Pelapor","Pengguna yang mengirim laporan kondisi tanaman."),
        ("Penyuluh","Pakar/pendamping yang memeriksa laporan dan memberi diagnosis serta saran."),
        ("Mitra Toko Obat","Pihak yang mengelola obat, stok, dan pesanan."),
        ("Admin","Pengguna yang menyetujui atau menolak pendaftaran Penyuluh/Mitra."),
        ("Sesi Berlangsung","Status laporan sesudah keputusan Penyuluh disimpan dan sesi chat dimulai."),
        ("Sesi Selesai","Status laporan setelah Penyuluh menutup sesi konsultasi."),
        ("SKPL/SRS","Spesifikasi Kebutuhan Perangkat Lunak / Software Requirements Specification; sumber kebutuhan SIHAMA."),
        ("Structure chart","Diagram hierarki modul dan hubungan kontrol program."),
        ("Transaksi atomik","Rangkaian operasi yang seluruhnya disimpan atau seluruhnya dibatalkan."),
    ]
    add_table(doc,["Istilah / Singkatan","Definisi"],sorted(glossary,key=lambda x:x[0].casefold()),"Definisi dan istilah")
    doc.add_heading("1.4   Aturan Penamaan dan Penomoran",level=2)
    add_body(doc,"Format kode rancangan adalah DPPL.SIHAMA.xxx-y. xxx adalah nomor Use Case SRS tiga digit; y adalah subfungsi. Kode FR pada matriks keterunutan ditulis sebagai ID FR karena SRS berfungsi sebagai SKPL dalam dokumen ini.")
    add_table(doc,["Bagian","Keterangan"],[
        ("DPPL","Dokumen perancangan"),
        ("SIHAMA","Nama/kode aplikasi"),
        ("xxx","Nomor fungsi utama yang dipetakan ke UC SRS"),
        ("y","Urutan subfungsi dalam fungsi utama"),
    ],"Komponen kode DPPL")
    ucmap=[
        ("001","Masuk ke Sistem","UC-01","FR-01"),("002","Mendaftar Akun","UC-02","FR-02, FR-03"),
        ("003","Membuat Laporan Hama/Penyakit","UC-03","FR-04 s.d. FR-10"),
        ("004","Memverifikasi dan Mendiagnosis Laporan","UC-04","FR-12 s.d. FR-16"),
        ("005","Mengelola Basis Data Gejala-Penyakit","UC-05","FR-07, NFR-07"),
        ("006","Membeli Obat (Keranjang dan Checkout)","UC-06","FR-22 s.d. FR-25"),
        ("007","Mengelola Produk dan Stok Obat","UC-07","FR-26"),
        ("008","Memproses Pesanan Masuk","UC-08","FR-25, FR-27"),
        ("009","Menyetujui Akun Penyuluh/Mitra","UC-09","FR-03"),
        ("010","Berkonsultasi via Chat","UC-10","FR-17 s.d. FR-21"),
        ("011","Melihat dan Mencari Riwayat Laporan","UC-11","FR-10, FR-11, FR-16"),
        ("012","Mencocokkan Gejala Otomatis","UC-P01","FR-07, FR-10"),
        ("013","Mengirim Notifikasi","UC-P02","FR-17, FR-25, FR-27"),
    ]
    add_table(doc,["xxx","Fungsi","Use Case","FR terkait"],ucmap,"Pemetaan nomor fungsi")
    add_body(doc,"Contoh: DPPL.SIHAMA.003-1 adalah subfungsi validasi foto pada fungsi 003. Layout memakai kode Layout001, Layout002, dan seterusnya; pesan memakai warningN, successN, dan infoN; prosedur mengikuti kode DPPL.SIHAMA. File diagram memakai nama deskriptif dan PNG dengan sumber SVG/Python. Nama tabel dan atribut mengikuti ERD M2 persis tanpa awalan t_; nama percakapan dan pesan menggunakan huruf kecil. Keputusan tanpa awalan t_ mengikuti ERD final, bukan konvensi opsional template.")
    doc.add_heading("1.5   Referensi",level=2)
    for ref in [
        "Kelompok 6. (2026). Software Requirements Specification (SRS) SIHAMA, SRS-RKPL-SIHAMA-001, versi yang tersedia pada berkas bertajuk FINAL.",
        "Kelompok 6. (2026). Dokumen Analisis Kebutuhan M2 SIHAMA, revisi ERD 30 November 2026.",
        "Program Studi Teknologi Rekayasa Perangkat Lunak, Sekolah Vokasi IPB. (2026). DPPL_2026_TRPL.docx (template).",
        "Flutter. (2026). Flutter documentation. https://docs.flutter.dev/ [USULAN: versi rujukan mengikuti SDK yang dipakai tim].",
        "Supabase. (2026). Supabase documentation. https://supabase.com/docs [USULAN: layanan backend dan PostgreSQL].",
    ]: add_body(doc,ref)
    add_proposed(doc,"Catatan sumber: berkas SRS bertajuk FINAL masih mencantumkan Version 0.1 pada Document Control, sedangkan riwayatnya juga memuat 0.2 dan 1.0 yang belum ditetapkan. DPPL ini merujuk isi SRS yang tersedia tanpa menyatakan versi SRS final yang telah disetujui.")

    doc.add_page_break()
    doc.add_heading("2   Rancangan Lingkungan Implementasi",level=1)
    add_body(doc,"Rancangan berorientasi aplikasi mobile potret. Teknologi proyek yang terlihat pada repository meliputi Flutter/Dart, Supabase Flutter, sqflite, dan Git. Kapasitas perangkat dan beberapa pilihan deployment belum ditetapkan pada sumber sehingga ditandai sebagai usulan.")
    doc.add_heading("2.1   Perangkat Keras (Hardware)",level=2)
    add_table(doc,["Komponen","Minimum [USULAN]","Digunakan / acuan"],[
        ("Prosesor","4 core setara Intel Core i3 / AMD Ryzen 3","Spesifikasi perangkat pengembang belum tersedia [USULAN - konfirmasi tim]"),
        ("RAM","8 GB","Belum dicatat pada dokumen sumber [USULAN - konfirmasi tim]"),
        ("Storage","SSD 256 GB","Belum dicatat pada dokumen sumber [USULAN - konfirmasi tim]"),
        ("Layar","1366 x 768","Pengembangan menggunakan workstation; resolusi belum dicatat [USULAN]"),
        ("Ponsel uji","Android/iOS yang mendukung Flutter; orientasi potret","Uji lebar tampilan 360, 390, 412 px sesuai NFR-02"),
        ("Koneksi Internet","Stabil untuk HTTPS dan unggah foto","Dibutuhkan untuk Supabase dan layanan berkas"),
    ],"Spesifikasi perangkat keras")
    doc.add_heading("2.2   Perangkat Lunak (Software)",level=2)
    add_body(doc,"Platform mengikuti pernyataan aplikasi mobile pada SRS 2.4 dan M2 6.4 serta struktur repository Flutter. Pernyataan antarmuka web pada SRS 3.3 diperlakukan sebagai inkonsistensi dan tidak dijadikan dasar rancangan UI.")
    add_table(doc,["Nama Software","Versi","Fungsi"],[
        ("Sistem Operasi","Windows (versi perangkat tim belum didokumentasikan)","Pengembangan; versi tepat [USULAN - konfirmasi tim]"),
        ("IDE","Visual Studio Code","Penulisan kode; terindikasi dari struktur workspace"),
        ("Framework/Bahasa","Flutter / Dart; pubspec menetapkan Dart ^3.14.0","Aplikasi mobile SIHAMA"),
        ("UI","Material UI / Material 3","Komponen antarmuka aplikasi"),
        ("Backend client","supabase_flutter ^2.18.3","Autentikasi, akses data, dan penyimpanan berkas"),
        ("Penyimpanan lokal","sqflite ^2.4.6","Penyimpanan SQLite lokal/fallback pada aplikasi"),
        ("Version Control","Git; repository GitHub ReikaaSc/sihama","Manajemen versi"),
        ("Desain/prototipe","Figma Make/React disebut SRS; aplikasi repository sekarang Flutter","Referensi UI; perlu selaraskan dokumentasi"),
        ("Pengujian","flutter_test / Flutter test","Pengujian aplikasi; versi mengikuti Flutter SDK"),
    ],"Perangkat lunak yang digunakan")
    doc.add_heading("2.3   Basis Data",level=2)
    add_proposed(doc,"DBMS [USULAN - konfirmasi tim]: PostgreSQL melalui Supabase untuk basis data relasional produksi, karena Supabase client telah digunakan repository dan mendukung relasi, constraint, autentikasi, serta penyimpanan berkas. Skema final yang tersedia mengikuti 15 tabel ERD M2; konfigurasi proyek dan skema server aktif belum dapat dipastikan dari dokumen sumber.")
    add_proposed(doc,"Penyimpanan lokal: SQLite melalui sqflite terdeteksi pada dependency dan lapisan data aplikasi. Perannya sebagai mode demo/cache harus dikonfirmasi; SQLite bukan pengganti basis data bersama untuk transaksi multi-pengguna.")
    add_proposed(doc,"Tool pengelola [USULAN]: Supabase Dashboard / SQL Editor atau DBeaver untuk meninjau PostgreSQL dan menjalankan migrasi terkontrol.")
    doc.add_heading("2.4   Arsitektur Jaringan",level=2)
    add_body(doc,"Alur konseptual: pengguna mobile berkomunikasi melalui HTTPS dengan layanan aplikasi; layanan memeriksa hak akses, menjalankan aturan bisnis, lalu membaca/menulis basis data relasional serta penyimpanan berkas. Notifikasi tersimpan pada tabel Notifikasi dan ditampilkan dalam aplikasi. Deployment di Supabase/PostgreSQL merupakan usulan yang perlu dikonfirmasi.")
    add_figure(doc,"topologi_jaringan","Topologi jaringan dan deployment SIHAMA")
    add_table(doc,["Komponen","Spesifikasi","Peran"],[
        ("Client","Ponsel Android/iOS; aplikasi Flutter; HTTPS","Input laporan, konsultasi, katalog, pesanan"),
        ("Layanan aplikasi","API/Supabase client [USULAN deployment]","Autentikasi, aturan bisnis, akses data"),
        ("Server basis data","PostgreSQL terkelola Supabase [USULAN]","Penyimpanan 15 tabel dan constraint"),
        ("Penyimpanan berkas","Object storage Supabase [USULAN]","Foto laporan, foto obat, bukti transfer"),
        ("Layanan notifikasi","Notifikasi in-app yang tersimpan di Notifikasi","Pemberitahuan untuk satu akun penerima"),
        ("Jaringan","HTTPS/TLS; koneksi Internet","Transport data antara client dan layanan"),
    ],"Spesifikasi komponen jaringan")

    doc.add_page_break()
    doc.add_heading("3   Perancangan Data",level=1)
    doc.add_heading("3.1   Daftar Tabel",level=2)
    descriptions={t[0]:t[1] for t in TABLES}
    pks={t[0]:t[2] for t in TABLES}
    add_table(doc,["Nama Tabel","Primary Key","Data Store","Deskripsi Isi"],[
        (name,pk,"SIHAMA_DB",descriptions[name]) for name,_,pk,_,_ in TABLES
    ],"Daftar tabel basis data")
    add_body(doc,"Data Store SIHAMA_DB adalah nama logis. Indikasi awal dan persentase kecocokan dihitung dari Laporan_Gejala x Gejala_Penyakit saat diperlukan; keranjang hanya state sementara antarmuka; badge/kartu rekomendasi dibangkitkan dari Penyakit_Obat. Hal tersebut tidak menambah tabel.")
    doc.add_heading("3.2   Struktur Tabel",level=2)
    add_body(doc,"Jenis data dan panjang berikut adalah rancangan implementasi karena Data Dictionary M2 menyebut format/domain tetapi tidak menetapkan DBMS, panjang, atau tipe SQL. Semua ukuran bertanda [USULAN - konfirmasi tim]. Mandatory Yes dipetakan ke Boleh NULL = NO; Mandatory No ke YES. ID contoh dipertahankan dan tipe FK disamakan dengan PK yang dirujuk.")
    add_proposed(doc,"Status pesanan [USULAN - konfirmasi tim]: status awal tetap DIPESAN. Status lanjutan yang diusulkan adalah DIPROSES, DIKIRIM, SELESAI, dan DITOLAK. Pembatalan, retur, dan batas minimum stok tetap belum ditetapkan; nilai usulan ini bukan keputusan final.")
    for idx,(name,desc,pk,constraints,fields) in enumerate(TABLES,1):
        doc.add_heading(f"3.2.{idx}   {name}",level=3)
        add_table(doc,["Identifikasi","Keterangan"],[
            ("Nama",name),("Deskripsi Isi",desc),("Primary Key",pk),("Constraint Integrity",constraints)
        ],f"Identifikasi tabel {name}")
        rows=[]
        for field in fields:
            fname,fdesc,typ,nullable,default,note=field
            rows.append((fname,fdesc+" [USULAN tipe/ukuran]" if "VARCHAR" in typ or "NUMERIC" in typ or typ=="INTEGER" else fdesc,typ,nullable,default,note))
        add_table(doc,["Nama Field","Deskripsi","Tipe & Length","Boleh NULL","Default","Keterangan"],rows,f"Struktur field {name}")
    doc.add_heading("3.3   Skema Relasi",level=2)
    add_body(doc,"ERD revisi 30 November 2026 menjadi acuan. Indikasi, kartu rekomendasi, persetujuan akun, dan keranjang bukan entitas tersendiri. Atribut PK ditulis tebal; FK ditulis miring.")
    add_figure(doc,"erd_sihama_15_tabel","ERD SIHAMA (15 tabel)")
    fk_map={
        "User":set(),
        "Detail_Penyuluh":{"id_user"},"Detail_Mitra_Toko":{"id_user"},
        "Laporan":{"id_user","id_penyuluh","id_penyakit"},
        "Gejala":set(),"Penyakit_Hama":set(),
        "Laporan_Gejala":{"id_laporan","id_gejala"},"Gejala_Penyakit":{"id_gejala","id_penyakit"},
        "percakapan":{"id_laporan"},"pesan":{"id_percakapan","id_user"},
        "Obat":{"id_user"},"Penyakit_Obat":{"id_penyakit","id_obat"},
        "Pesanan":{"id_user","id_laporan"},"Detail_Pesanan":{"id_pesanan","id_obat"},
        "Notifikasi":{"id_user"},
    }
    relrows=[]
    for name,desc,pk,constraints,fields in TABLES:
        pk_names=set(pk.split(" + "))
        parts=[]
        for item in fields:
            fname=item[0]
            ispk=fname in pk_names
            isfk=fname in fk_map[name]
            suffix=" (PK, FK)" if ispk and isfk else " (PK)" if ispk else " (FK)" if isfk else ""
            parts.append((fname+suffix,ispk,isfk))
        relrows.append((name,parts))
    add_caption(doc,"Tabel","Skema relasi SIHAMA",TABLE_COUNTER+1)
    TABLE_COUNTER+=1
    rel=doc.add_table(rows=1,cols=2); rel.style="Normal Table"
    for i,h in enumerate(["Tabel","Atribut (PK tebal; FK miring)"]):
        set_cell_text(rel.rows[0].cells[i],h,True,"FFFFFF",8); shade(rel.rows[0].cells[i],GREEN)
    set_repeat_header(rel.rows[0])
    for name,parts in relrows:
        cells=rel.add_row().cells
        set_cell_text(cells[0],name,size=8)
        cells[1].text=""
        p=cells[1].paragraphs[0]
        for idx,(attr,ispk,isfk) in enumerate(parts):
            if idx: p.add_run(", ")
            r=p.add_run(attr); r.bold=ispk; r.italic=isfk; r.font.size=Pt(8)
    doc.add_paragraph()
    cardinalities=[
        ("User (Pelapor)","Laporan","1:M","Satu Pelapor membuat 0..banyak laporan; satu laporan memiliki satu Pelapor."),
        ("User (Penyuluh)","Laporan","1:M","Penyuluh menangani 0..banyak laporan; laporan ditangani paling banyak satu Penyuluh."),
        ("Laporan","Laporan_Gejala","1:M","Laporan dapat memiliki 0..banyak gejala."),
        ("Gejala","Laporan_Gejala","1:M","Gejala dapat dipilih pada banyak laporan."),
        ("Gejala","Gejala_Penyakit","1:M","Gejala dapat terkait ke banyak hama/penyakit."),
        ("Penyakit_Hama","Gejala_Penyakit","1:M","Penyakit/hama memiliki satu atau lebih gejala referensi."),
        ("Penyakit_Hama","Laporan","1:M","Diagnosis akhir dapat dipakai pada banyak laporan."),
        ("Laporan","percakapan","1:0..1","Satu laporan paling banyak memiliki satu percakapan (UNIQUE id_laporan)."),
        ("percakapan","pesan","1:M","Percakapan memuat banyak pesan teks."),
        ("User","pesan","1:M","Satu pengguna dapat mengirim banyak pesan."),
        ("User (Mitra Toko)","Obat","1:M","Satu Mitra menjual banyak obat."),
        ("Penyakit_Hama","Penyakit_Obat","1:M","Penyakit/hama memiliki banyak rekomendasi obat."),
        ("Obat","Penyakit_Obat","1:M","Obat dapat direkomendasikan untuk banyak penyakit."),
        ("User (Pelapor)","Pesanan","1:M","Pelapor membuat banyak pesanan."),
        ("Laporan","Pesanan","1:M","Satu laporan dapat menjadi asal beberapa pesanan; FK opsional."),
        ("Pesanan","Detail_Pesanan","1:M","Setiap Pesanan berisi satu atau lebih detail."),
        ("Obat","Detail_Pesanan","1:M","Obat dapat muncul pada banyak rincian pesanan."),
        ("User","Notifikasi","1:M","Satu akun menerima banyak notifikasi."),
        ("User","Detail_Penyuluh","1:0..1","Satu akun Penyuluh memiliki paling banyak satu profil."),
        ("User","Detail_Mitra_Toko","1:0..1","Satu akun Mitra memiliki paling banyak satu profil toko."),
    ]
    add_table(doc,["Entitas A","Entitas B","Kardinalitas","Aturan"],cardinalities,"Kardinalitas relasi")
    add_body(doc,"Validasi role pada FK (misalnya Laporan.id_user harus PELAPOR dan Obat.id_user harus MITRA_TOKO) dilakukan pada lapisan layanan atau kebijakan basis data; ERD tidak menambah tabel role. Penghapusan data master yang masih direferensikan ditolak.")

    doc.add_page_break()
    doc.add_heading("4   Perancangan Arsitektural",level=1)
    doc.add_heading("4.1   Struktur Program yang Diperoleh",level=2)
    add_body(doc,"SIHAMA memiliki satu akar aplikasi dan sepuluh modul logis. Modul UI meneruskan input ke fungsi domain, fungsi menggunakan layanan data/berkas, dan Notification Service mencatat peristiwa setelah operasi utama berhasil.")
    add_figure(doc,"structure_chart","Structure chart SIHAMA")
    modules=[
        ("Auth & Account Module","001, 002, 009","Autentikasi, registrasi, persetujuan akun"),
        ("Report Management Module","003, 011","Form laporan, status, dan riwayat"),
        ("Initial Indication Engine","012","Pencocokan gejala saat dibutuhkan"),
        ("Expert Verification Module","004","Keputusan, diagnosis, saran"),
        ("Consultation Chat Module","010","Sesi dan pesan teks"),
        ("Knowledge Base Management Module","005","Gejala, penyakit, relasi"),
        ("Catalog & Order Module","006","Katalog, state keranjang, checkout"),
        ("Partner Store Management Module","007, 008","Produk, stok, pesanan Mitra"),
        ("Notification Service","013","Notifikasi dalam aplikasi"),
        ("Database & File Storage","Cross-cutting","Persistensi seluruh tabel dan berkas"),
    ]
    add_table(doc,["Modul","Kode fungsi","Tanggung jawab"],modules,"Modul SIHAMA")
    doc.add_heading("4.2   Dekomposisi Fungsional Modul",level=2)
    add_body(doc,"Setiap subfungsi berkode DPPL.SIHAMA.xxx-y dipetakan ke satu prosedur pada Bab 6. Kolom Keterangan menandai validasi atau layanan lintas modul yang bukan alur layar tersendiri.")
    add_table(doc,["No DPPL","Fungsi / Proses","Data Input","Data Output","Keterangan"],[
        (f"DPPL.SIHAMA.{p[0]}",p[1],p[3],p[4],"Transaksi atomik / validasi hak akses bila relevan") for p in PROCS
    ],"Dekomposisi fungsional modul")

    doc.add_page_break()
    doc.add_heading("5   Perancangan Antarmuka",level=1)
    doc.add_heading("5.1   Spesifikasi Antarmuka",level=2)
    add_body(doc,"Semua layar dirancang dalam orientasi potret dan bahasa Indonesia sederhana. Layout S01-S21 diturunkan dari daftar prototype SRS; S22-S27 adalah rancangan layar tambahan untuk Admin, keranjang, checkout, konfirmasi, dan mulai sesi chat. Setiap objek yang ditampilkan pada wireframe memiliki Id_Objek yang sama dengan tabel objek.")
    for screen in SCREEN_DATA:
        sid,title,actor,code,fields,buttons,behavior=screen
        doc.add_heading(f"Layout{sid[1:]} - {title}",level=3)
        add_body(doc,"a. Nama Pengguna")
        add_body(doc,actor)
        add_body(doc,"b. Nama Modul / Fungsi")
        add_body(doc,code)
        add_body(doc,"Data Input: "+("; ".join(fields) if fields else "Tidak ada input langsung.")+"\nData Output: "+behavior)
        add_body(doc,"c. Deskripsi")
        add_body(doc,"Antarmuka potret SIHAMA untuk "+title.lower()+". Komponen utama:")
        component_rows=[("Header",1,"Judul layar dan navigasi kembali")]
        component_rows += [("Field/Informasi",1,label) for label in fields[:6]]
        component_rows += [("Aksi",1,label) for label in buttons]
        add_table(doc,["Nama Komponen","Jumlah","Keterangan"],component_rows,f"Komponen {sid} - {title}")
        add_body(doc,"d. Spesifikasi Layar Utama")
        add_figure(doc,f"wireframe_{sid.lower()}",f"Wireframe {sid} - {title}")
        add_body(doc,"Percabangan: tombol kembali menuju layar asal; aksi utama menjalankan kode DPPL terkait; validasi gagal mempertahankan input yang aman dan menampilkan pesan; aksi berhasil menuju layar lanjutan yang disebut pada tabel objek.")
        add_body(doc,"e. Spesifikasi Objek pada Layar")
        object_rows=[]
        for i,label in enumerate(fields):
            object_rows.append((f"F{i+1:02d}","Field / informasi",label+"; divalidasi sesuai FR terkait."))
        for i,label in enumerate(buttons):
            action=behavior
            if "Akhiri" in label: action="Hanya Penyuluh penangan; menutup sesi dan menonaktifkan input pesan (DPPL.SIHAMA.010-3)."
            if "Mulai" in label: action="Hanya Penyuluh; membuat percakapan paling banyak satu per laporan (DPPL.SIHAMA.010-1)."
            if "Kirim laporan" in label: action="Foto wajib; simpan Laporan dan Laporan_Gejala atomik (DPPL.SIHAMA.003-5)."
            if "Konfirmasi" in label: action="Memeriksa keranjang, bukti, dan stok lalu checkout atomik (DPPL.SIHAMA.006-4)."
            if "Sesuai" in label: action="Tampilkan hanya jika indikasi tersedia; diagnosis/saran wajib sesuai kondisi (DPPL.SIHAMA.004-2 s.d. 004-5)."
            object_rows.append((f"B{i+1:02d}","Button",f"{label}: {action}"))
        if not object_rows: object_rows=[("L01","Label","Menampilkan informasi halaman dan keadaan data.")]
        add_table(doc,["Id_Objek","Jenis","Keterangan reaksi sistem"],object_rows,f"Objek layar {sid} - {title}")
        add_body(doc,"f. Spesifikasi Layar Pesan")
        add_figure(doc,f"pesan_{sid.lower()}",f"Layar pesan {sid} - {title}")
        add_table(doc,["Id_Pesan","Jenis","Isi Pesan","Muncul Ketika"],[
            (f"warning{sid[1:]}","Peringatan","Lengkapi data wajib dan periksa kembali sebelum melanjutkan.","Validasi form gagal; detail spesifik mengikuti prosedur Bab 6."),
            (f"success{sid[1:]}","Sukses","Perubahan berhasil disimpan.","Operasi berhasil dikonfirmasi layanan."),
            (f"info{sid[1:]}","Informasi","Tidak ada data untuk ditampilkan atau status akun/pesanan perlu diperhatikan.","Hasil kosong atau status menunggu/selesai."),
        ],f"Pesan layar {sid} - {title}")
    doc.add_page_break()
    doc.add_heading("6   Perancangan Prosedural",level=1)
    add_body(doc,"Pseudocode menggunakan parameter terikat dan transaksi untuk operasi multi-tabel. Perubahan data ditolak bila actor, pemilik, status awal, atau referensi tidak sesuai. Penyimpanan berkas dilakukan sebelum commit referensi; berkas orphan yang gagal ditautkan dibersihkan melalui mekanisme retry.")
    add_table(doc,["Use Case / Alur","Penanganan dalam prosedur","Kode DPPL"],[
        ("UC-03 A1","Ubah gejala; foto/gejala dipertahankan, deskripsi dikosongkan, pencocokan ulang.","003-4"),
        ("UC-03 A2","Tanpa gejala/kecocokan: tandai indikasi tidak tersedia; laporan tetap dapat diajukan.","003-2, 012-1"),
        ("UC-03 E1","Koneksi putus: tampilkan gagal kirim, tidak menyimpan laporan, kirim ulang setelah koneksi pulih; draft offline tidak dijanjikan.","003-5"),
        ("UC-03 E2","Foto hilang/gagal unggah: tolak kirim dan tetap di formulir untuk pilih ulang.","003-1, 003-5"),
        ("UC-04 A1","Data kurang jelas: simpan keputusan/saran yang valid lalu gunakan chat teks untuk meminta rincian tambahan.","004-5, 010-1, 010-2"),
        ("UC-04 A2","Tanpa indikasi: lewati pilihan kesesuaian dan wajibkan diagnosis.","004-2, 004-3"),
        ("UC-04 E1/E2","Bidang wajib kosong atau server gagal: tampilkan error; keputusan dan status tidak berubah.","004-2 s.d. 004-5"),
        ("UC-06 A1","Produk tidak tersedia/stok habis: jelaskan stok dan tampilkan pilihan lain; checkout tidak dibuat.","006-1, 006-3"),
        ("UC-06 E1/E2","Keranjang kosong/bukti hilang atau stok berubah: tolak checkout; pertahankan keranjang untuk koreksi.","006-3, 006-4"),
        ("UC-07 A1","Perubahan terbatas pada harga/stok tetap memakai validasi kepemilikan dan batas nilai.","007-1"),
        ("UC-07 E1/E2","Harga/stok tidak valid atau simpan gagal: tampilkan kesalahan; data lama tidak berubah.","007-1"),
        ("UC-08 A1/E1","Penolakan hanya mengikuti kebijakan yang disepakati; kegagalan simpan mempertahankan status lama.","008-1"),
        ("UC-10 A1/E1","Pelapor tidak dapat mengirim sebelum/sesudah sesi; pesan gagal karena koneksi tidak tersimpan dan dapat dicoba ulang.","010-2, 010-3"),
        ("UC-11 A1/A2/A3/E1","Diajukan menampilkan indikasi saja; hasil kosong memberi keadaan kosong; informasi tambahan lewat chat; gagal muat menyediakan coba lagi.","011-1"),
    ],"Pemetaan alur alternatif dan exception")
    for idx,proc in enumerate(PROCS,1):
        code,title,actor,inputs,output,initial,final,steps,pseudo,query=proc
        doc.add_heading(f"6.{idx}   {title} ({code})",level=2)
        add_table(doc,["Elemen","Spesifikasi"],[
            ("Kode Perancangan",f"DPPL.SIHAMA.{code}"),
            ("Input",inputs),("Output",output),("Initial State",initial),("Final State",final),("Pengguna",actor),
        ],f"Spesifikasi prosedur {code}")
        add_body(doc,"Alur Proses (activity diagram)")
        add_figure(doc,f"activity_{code.replace('-','_')}",f"Activity diagram DPPL.SIHAMA.{code} - {title}")
        add_body(doc,"Pseudocode / Algoritma")
        add_body(doc,pseudo)
        add_body(doc,"Spesifikasi Query (parameterized)")
        add_body(doc,query)
    doc.add_page_break()
    doc.add_heading("7   Matriks Keterunutan",level=1)
    fr_map={
        "FR-01":"001-1","FR-02":"002-1, 002-2","FR-03":"009-1, 009-2","FR-04":"003-1, 003-5",
        "FR-05":"003-2","FR-06":"003-3","FR-07":"003-2, 005-1, 005-2, 012-1","FR-08":"003-4",
        "FR-09":"003-5","FR-10":"012-1, 011-1","FR-11":"011-1","FR-12":"004-1","FR-13":"004-2",
        "FR-14":"004-3","FR-15":"004-4","FR-16":"004-5","FR-17":"013-2","FR-18":"010-1",
        "FR-19":"010-2","FR-20":"010-3","FR-21":"010-4","FR-22":"006-1","FR-23":"006-2",
        "FR-24":"006-3","FR-25":"006-4, 013-3","FR-26":"007-1","FR-27":"008-1, 013-3",
    }
    fr_names=[
        "Login","Pendaftaran akun","Persetujuan akun","Foto wajib","Gejala opsional","Deskripsi tambahan",
        "Pencocokan gejala","Ubah gejala","Simpan laporan","Indikasi awal","Riwayat laporan",
        "Antrean Penyuluh","Keputusan Sesuai/Tidak sesuai","Diagnosis Penyuluh","Saran perawatan",
        "Simpan keputusan dan status","Notifikasi keputusan","Mulai sesi oleh Penyuluh","Pesan teks",
        "Akhiri sesi oleh Penyuluh","Kartu rekomendasi obat","Katalog obat","Keranjang","Bukti transfer",
        "Simpan pesanan dan notifikasi","Kelola produk/stok","Proses pesanan masuk",
    ]
    add_table(doc,["No","Fungsionalitas","No SKPL","No DPPL"],[
        (str(i),fr_names[i-1],f"FR-{i:02d}",", ".join("DPPL.SIHAMA."+c for c in fr_map[f"FR-{i:02d}"].split(", ")))
        for i in range(1,28)
    ],"Matriks keterunutan FR")
    add_body(doc,"Pemetaan kebutuhan nonfungsional dan aturan bisnis:")
    nfr=[
        ("NFR-01","Bahasa sederhana dan konsisten","Bab 1.3; Layout S01-S27; data nama_gejala","5.1"),
        ("NFR-02","Mobile potret pada lebar 360/390/412 px","Bab 2.2; Layout S01-S27","5.1"),
        ("NFR-03","Target halaman/daftar <= 3 detik; perlu uji","DPPL.SIHAMA.012-1 dan 011-1; Bab 2.4","6"),
        ("NFR-04","Akses berbasis peran","DPPL.SIHAMA.001-1, 004-1, 007-1, 009-1, 010-1","6"),
        ("NFR-05","Transisi status laporan berurutan","DPPL.SIHAMA.003-5, 004-5, 010-3","3.2; 6"),
        ("NFR-06","Validasi tipe/ukuran file dan kegagalan upload","DPPL.SIHAMA.003-1, 006-3","2.4; 5.1; 6"),
        ("NFR-07","Kelola data master oleh peran berwenang","DPPL.SIHAMA.005-1, 005-2, 007-1","4.2; 6"),
        ("NFR-08","Identitas dan relasi laporan/chat/pesanan","Bab 3.1-3.3; DPPL.SIHAMA.010-1, 006-4","3"),
    ]
    add_table(doc,["ID","Kebutuhan","Rancangan yang memenuhi","Rujukan"],nfr,"Keterunutan NFR")
    br=[
        ("BR-01","Foto laporan wajib","DPPL.SIHAMA.003-1, 003-5","5.1; 6"),
        ("BR-02","Gejala dan deskripsi opsional","DPPL.SIHAMA.003-2, 003-3","5.1; 6"),
        ("BR-03","Indikasi awal bukan diagnosis final","DPPL.SIHAMA.003-2, 012-1, 004-3","1.2; 5.1; 6"),
        ("BR-04","Keputusan wajib bila indikasi ada; diagnosis pada kondisi yang diwajibkan","DPPL.SIHAMA.004-2, 004-3","5.1; 6"),
        ("BR-05","Status laporan DIAJUKAN -> SESI_BERLANGSUNG -> SESI_SELESAI","DPPL.SIHAMA.003-5, 004-5, 010-3","3.2; 6"),
        ("BR-06","Penyuluh memulai/mengakhiri chat; chat teks","DPPL.SIHAMA.010-1, 010-2, 010-3","3.2; 5.1; 6"),
        ("BR-07","Pembelian opsional, tanpa payment gateway","DPPL.SIHAMA.006-1 s.d. 006-4","2.3; 5.1; 6"),
        ("BR-08","Status pesanan terpisah dari laporan; awal DIPESAN","DPPL.SIHAMA.006-4, 008-1","3.2; 6"),
    ]
    add_table(doc,["ID","Aturan Bisnis","Rancangan yang memenuhi","Rujukan"],br,"Keterunutan BR")

    doc.core_properties.title="DPPL SIHAMA Kelompok 6"
    doc.core_properties.subject="Dokumen Perancangan Perangkat Lunak SIHAMA"
    doc.core_properties.author="Kelompok 6 - TRPL"
    doc.core_properties.keywords="SIHAMA, DPPL, Sistem Informasi Hama dan Penyakit Tanaman"
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    doc.save(OUTPUT)
    print(f"Saved {OUTPUT}")
    print(f"Tables: {TABLE_COUNTER}; figures: {FIGURE_COUNTER}; procedures: {len(PROCS)}; layouts: {len(SCREEN_DATA)}")


if __name__=="__main__":
    prepare_diagrams()
    build_document()
