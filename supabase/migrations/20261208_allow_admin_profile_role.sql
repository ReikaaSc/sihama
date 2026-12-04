begin;

do $$
declare
  role_constraint record;
begin
  for role_constraint in
    select constraint_row.conname
    from pg_constraint constraint_row
    where constraint_row.conrelid = 'public.profil_petani'::regclass
      and constraint_row.contype = 'c'
      and (
        pg_get_constraintdef(constraint_row.oid) ilike '%peran%'
        or pg_get_constraintdef(constraint_row.oid) ilike '%access_role%'
      )
  loop
    execute format(
      'alter table public.profil_petani drop constraint %I',
      role_constraint.conname
    );
  end loop;
end;
$$;

alter table public.profil_petani
  add constraint profil_petani_peran_akses_check
  check (peran_akses in ('pelapor', 'penyuluh', 'mitra_toko', 'admin'));

commit;
