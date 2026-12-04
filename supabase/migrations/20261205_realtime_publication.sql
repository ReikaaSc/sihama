-- Aktifkan perubahan langsung untuk tabel yang diamati aplikasi SIHAMA.
-- Aman dijalankan ulang setelah semua tabel tersedia.
begin;

do $$
declare
  v_table text;
  v_tables text[] := array[
    'laporan',
    'laporan_gejala',
    'penyakit',
    'penyakit_gejala',
    'penyakit_produk',
    'gejala',
    'produk',
    'pesanan',
    'rincian_pesanan',
    'profil_petani',
    'profil_penyuluh',
    'profil_toko',
    'notifikasi',
    'permintaan_verifikasi',
    'dokumen_verifikasi',
    'log_aktivitas'
  ];
begin
  if not exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    raise exception 'Publication supabase_realtime tidak ditemukan.';
  end if;

  foreach v_table in array v_tables
  loop
    if to_regclass(format('public.%I', v_table)) is null then
      raise exception 'Tabel public.% tidak ditemukan.', v_table;
    end if;

    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = v_table
    ) then
      execute format(
        'alter publication supabase_realtime add table public.%I',
        v_table
      );
    end if;
  end loop;
end;
$$;

commit;
