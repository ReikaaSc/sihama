delete from public.produk
where dibuat_oleh is null
  and nama in (
    'Kocide 54 WDG',
    'Nordox 56 WP',
    'Score 250 EC',
    'Dithane M-45 80 WP'
  );
