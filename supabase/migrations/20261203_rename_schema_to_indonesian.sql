-- Migrasi satu kali: ganti nama tabel dan kolom SIHAMA tanpa menghapus data.
-- Jalankan pada basis data lama sebelum schema.sql versi Bahasa Indonesia.
begin;

alter table public.farmer_profiles rename to profil_petani;
alter table public.reports rename to laporan;
alter table public.diagnosis_references rename to referensi_diagnosis;
alter table public.products rename to produk;
alter table public.market_orders rename to pesanan;
alter table public.chat_messages rename to pesan_percakapan;
alter table public.diseases rename to penyakit;
alter table public.symptoms rename to gejala;
alter table public.disease_symptoms rename to penyakit_gejala;
alter table public.report_symptoms rename to laporan_gejala;
alter table public.disease_medicines rename to penyakit_produk;
alter table public.order_items rename to rincian_pesanan;
alter table public.adviser_profiles rename to profil_penyuluh;
alter table public.shop_profiles rename to profil_toko;
alter table public.notifications rename to notifikasi;
alter view public.public_shop_profiles rename to profil_toko_publik;

alter table public.profil_petani rename column user_id to pengguna_id;
alter table public.profil_petani rename column name to nama;
alter table public.profil_petani rename column role to peran;
alter table public.profil_petani rename column access_role to peran_akses;
alter table public.profil_petani rename column region to wilayah;
alter table public.profil_petani rename column phone to telepon;
alter table public.profil_petani rename column address to alamat;
alter table public.profil_petani rename column created_at to dibuat_pada;

alter table public.laporan rename column owner_id to pemilik_id;
alter table public.laporan rename column crop to tanaman;
alter table public.laporan rename column location to lokasi;
alter table public.laporan rename column description to deskripsi;
alter table public.laporan rename column date to tanggal;
alter table public.laporan rename column photo_path to jalur_foto;
alter table public.laporan rename column recommendation to rekomendasi;
alter table public.laporan rename column disease_id to penyakit_id;
alter table public.laporan rename column adviser_id to penyuluh_id;

alter table public.referensi_diagnosis rename column name to nama;
alter table public.referensi_diagnosis rename column category to kategori;
alter table public.referensi_diagnosis rename column short_description to deskripsi_singkat;
alter table public.referensi_diagnosis rename column affected_plant_parts to bagian_tanaman_terdampak;
alter table public.referensi_diagnosis rename column growth_phase to fase_pertumbuhan;
alter table public.referensi_diagnosis rename column first_symptoms to gejala_awal;
alter table public.referensi_diagnosis rename column typical_causes to penyebab_umum;
alter table public.referensi_diagnosis rename column more_info to info_lanjutan;

alter table public.produk rename column created_by to dibuat_oleh;
alter table public.produk rename column name to nama;
alter table public.produk rename column category to kategori;
alter table public.produk rename column price to harga;
alter table public.produk rename column stock to stok;
alter table public.produk rename column description to deskripsi;
alter table public.produk rename column photo_path to jalur_foto;

alter table public.pesanan rename column customer_id to pelanggan_id;
alter table public.pesanan rename column seller_id to penjual_id;
alter table public.pesanan rename column customer_name to nama_pelanggan;
alter table public.pesanan rename column customer_phone to telepon_pelanggan;
alter table public.pesanan rename column delivery_address to alamat_pengiriman;
alter table public.pesanan rename column date to tanggal;
alter table public.pesanan rename column items to rincian;
alter table public.pesanan rename column total to total_harga;
alter table public.pesanan rename column transfer_proof_path to jalur_bukti_transfer;
alter table public.pesanan rename column report_id to laporan_id;

alter table public.pesan_percakapan rename column report_id to laporan_id;
alter table public.pesan_percakapan rename column sender_id to pengirim_id;
alter table public.pesan_percakapan rename column sender_role to peran_pengirim;
alter table public.pesan_percakapan rename column sender_name to nama_pengirim;
alter table public.pesan_percakapan rename column message to pesan;
alter table public.pesan_percakapan rename column sent_at to dikirim_pada;

alter table public.penyakit rename column legacy_slug to slug_lama;
alter table public.penyakit rename column name to nama;
alter table public.penyakit rename column category to kategori;
alter table public.penyakit rename column description to deskripsi;
alter table public.penyakit rename column general_treatment to penanganan_umum;
alter table public.penyakit rename column affected_plant_parts to bagian_tanaman_terdampak;
alter table public.penyakit rename column growth_phase to fase_pertumbuhan;
alter table public.penyakit rename column first_symptoms to gejala_awal;
alter table public.penyakit rename column typical_causes to penyebab_umum;
alter table public.penyakit rename column more_info to info_lanjutan;

alter table public.gejala rename column name to nama;
alter table public.gejala rename column icon_path to jalur_ikon;
alter table public.penyakit_gejala rename column disease_id to penyakit_id;
alter table public.penyakit_gejala rename column symptom_id to gejala_id;
alter table public.laporan_gejala rename column report_id to laporan_id;
alter table public.laporan_gejala rename column symptom_id to gejala_id;
alter table public.penyakit_produk rename column disease_id to penyakit_id;
alter table public.penyakit_produk rename column medicine_id to produk_id;

alter table public.rincian_pesanan rename column order_id to pesanan_id;
alter table public.rincian_pesanan rename column medicine_id to produk_id;
alter table public.rincian_pesanan rename column product_name to nama_produk;
alter table public.rincian_pesanan rename column quantity to jumlah;
alter table public.rincian_pesanan rename column unit_price to harga_satuan;

alter table public.profil_penyuluh rename column user_id to pengguna_id;
alter table public.profil_penyuluh rename column certification_number to nomor_sertifikasi;
alter table public.profil_penyuluh rename column institution to lembaga;
alter table public.profil_toko rename column user_id to pengguna_id;
alter table public.profil_toko rename column shop_name to nama_toko;
alter table public.profil_toko rename column legality to legalitas;

alter table public.notifikasi rename column user_id to pengguna_id;
alter table public.notifikasi rename column report_id to laporan_id;
alter table public.notifikasi rename column order_id to pesanan_id;
alter table public.notifikasi rename column message to pesan;
alter table public.notifikasi rename column date to tanggal;
alter table public.notifikasi rename column status_read to sudah_dibaca;
alter view public.profil_toko_publik rename column shop_name to nama_toko;

commit;
