create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

begin;

alter table public.laporan
  add column if not exists dibuat_pada timestamptz not null default now(),
  add column if not exists pembersihan_dijadwalkan_pada timestamptz;

create index if not exists laporan_belum_diambil_kedaluwarsa_idx
  on public.laporan(dibuat_pada)
  where status = 'Diajukan' and penyuluh_id is null;

create or replace function public.protect_report_cleanup_fields()
returns trigger
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
begin
  if auth.uid() is not null then
    if tg_op = 'INSERT' then
      new.dibuat_pada := now();
      new.pembersihan_dijadwalkan_pada := null;
    elsif old.pembersihan_dijadwalkan_pada is not null
       or new.dibuat_pada is distinct from old.dibuat_pada
       or new.pembersihan_dijadwalkan_pada
          is distinct from old.pembersihan_dijadwalkan_pada then
      raise exception 'Waktu pembuatan dan klaim pembersihan laporan tidak dapat diubah.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists protect_report_cleanup_fields on public.laporan;
create trigger protect_report_cleanup_fields
  before insert or update on public.laporan
  for each row execute procedure public.protect_report_cleanup_fields();

create or replace function public.claim_expired_unclaimed_reports(
  p_batch_size integer default 100
)
returns table (laporan_id text, pemilik_id uuid, jalur_foto text)
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Hanya service role yang dapat mengklaim laporan kedaluwarsa.';
  end if;
  if p_batch_size is null or p_batch_size < 1 or p_batch_size > 500 then
    raise exception 'Ukuran batch harus antara 1 dan 500.';
  end if;

  return query
  with candidates as (
    select report.id
    from public.laporan report
    where report.status = 'Diajukan'
      and report.penyuluh_id is null
      and report.dibuat_pada < now() - interval '7 days'
      and (
        report.pembersihan_dijadwalkan_pada is null
        or report.pembersihan_dijadwalkan_pada < now() - interval '30 minutes'
      )
    order by report.dibuat_pada
    limit p_batch_size
    for update skip locked
  )
  update public.laporan report
  set pembersihan_dijadwalkan_pada = now()
  from candidates
  where report.id = candidates.id
  returning report.id, report.pemilik_id, report.jalur_foto;
end;
$$;

create or replace function public.release_expired_unclaimed_reports(
  p_report_ids text[]
)
returns integer
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  released_count integer;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Hanya service role yang dapat melepas klaim laporan.';
  end if;
  if p_report_ids is null or cardinality(p_report_ids) = 0 then
    return 0;
  end if;

  update public.laporan
  set pembersihan_dijadwalkan_pada = null
  where id = any(p_report_ids)
    and pembersihan_dijadwalkan_pada is not null;
  get diagnostics released_count = row_count;
  return released_count;
end;
$$;

create or replace function public.finalize_expired_unclaimed_reports(
  p_report_ids text[]
)
returns integer
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  report record;
  deleted_count integer := 0;
  affected_count integer;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Hanya service role yang dapat menyelesaikan pembersihan laporan.';
  end if;
  if p_report_ids is null or cardinality(p_report_ids) = 0 then
    return 0;
  end if;
  if cardinality(p_report_ids) > 500 then
    raise exception 'Jumlah laporan dalam satu batch tidak boleh melebihi 500.';
  end if;

  for report in
    select item.id, item.pemilik_id
    from public.laporan item
    where item.id = any(p_report_ids)
      and item.pembersihan_dijadwalkan_pada is not null
      and item.status = 'Diajukan'
      and item.penyuluh_id is null
      and item.dibuat_pada < now() - interval '7 days'
    for update
  loop
    insert into public.notifikasi_akun (pengguna_id, pesan)
    values (
      report.pemilik_id,
      'Laporan ' || report.id ||
        ' dihapus otomatis karena belum diambil penyuluh selama lebih dari 7 hari.'
    );

    delete from public.laporan item
    where item.id = report.id
      and item.pembersihan_dijadwalkan_pada is not null;
    get diagnostics affected_count = row_count;
    deleted_count := deleted_count + affected_count;
  end loop;

  return deleted_count;
end;
$$;

revoke all on function public.claim_expired_unclaimed_reports(integer)
  from public, anon, authenticated;
revoke all on function public.release_expired_unclaimed_reports(text[])
  from public, anon, authenticated;
revoke all on function public.finalize_expired_unclaimed_reports(text[])
  from public, anon, authenticated;
grant execute on function public.claim_expired_unclaimed_reports(integer)
  to service_role;
grant execute on function public.release_expired_unclaimed_reports(text[])
  to service_role;
grant execute on function public.finalize_expired_unclaimed_reports(text[])
  to service_role;

do $$
begin
  if to_regclass('vault.decrypted_secrets') is null then
    raise exception 'Supabase Vault belum tersedia. Tambahkan secret yang dijelaskan di supabase/README.md.';
  end if;
  if not exists (
    select 1 from vault.decrypted_secrets
    where name = 'sihama_project_url'
  ) or not exists (
    select 1 from vault.decrypted_secrets
    where name = 'sihama_cleanup_publishable_key'
  ) or not exists (
    select 1 from vault.decrypted_secrets
    where name = 'sihama_cleanup_cron_secret'
  ) then
    raise exception 'Secret sihama_project_url, sihama_cleanup_publishable_key, dan sihama_cleanup_cron_secret harus dibuat di Supabase Vault sebelum migrasi ini.';
  end if;
end;
$$;

do $$
declare
  existing_job_id bigint;
begin
  select jobid into existing_job_id
  from cron.job
  where jobname = 'sihama-cleanup-unclaimed-reports';
  if existing_job_id is not null then
    perform cron.unschedule(existing_job_id);
  end if;

  perform cron.schedule(
    'sihama-cleanup-unclaimed-reports',
    '0 * * * *',
    $job$
      select net.http_post(
        url := rtrim(
          (select decrypted_secret from vault.decrypted_secrets
           where name = 'sihama_project_url'),
          '/'
        ) || '/functions/v1/cleanup-unclaimed-reports',
        headers := jsonb_build_object(
          'apikey',
          (
            select decrypted_secret from vault.decrypted_secrets
            where name = 'sihama_cleanup_publishable_key'
          ),
          'x-cleanup-secret',
          (
            select decrypted_secret from vault.decrypted_secrets
            where name = 'sihama_cleanup_cron_secret'
          ),
          'Content-Type',
          'application/json'
        ),
        body := '{}'::jsonb
      );
    $job$
  );
end;
$$;

commit;
