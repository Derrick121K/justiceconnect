alter table public.practice_documents add column quarantine_purged_at timestamptz;
-- A dedicated Auth user on a trusted scanner host needs one manually enrolled ID.
create table private.document_scanners (user_id uuid primary key references auth.users(id) on delete cascade);
revoke all on private.document_scanners from public, anon, authenticated;
create function private.is_document_scanner() returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from private.document_scanners where user_id=auth.uid());
$$;
revoke all on function private.is_document_scanner() from public;
grant execute on function private.is_document_scanner() to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('jcstudio-private','jcstudio-private',false,3145728,array['application/pdf','image/png','image/jpeg'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

create table private.vault_settings(singleton boolean primary key default true check(singleton), intake_open boolean not null default false);
insert into private.vault_settings default values;
revoke all on private.vault_settings from public, anon, authenticated;
create function private.vault_intake_open() returns boolean language sql stable security definer set search_path = '' as $$
  select intake_open from private.vault_settings where singleton;
$$;
revoke all on function private.vault_intake_open() from public;
grant execute on function private.vault_intake_open() to authenticated;

drop policy "studio editors add document records" on public.practice_documents;
create policy "register pending vault file" on public.practice_documents for insert to authenticated with check (
  private.vault_intake_open() and uploaded_by=auth.uid() and private.can_edit_practice_matter(matter_id) and scan_status='pending'
  and storage_bucket='jcstudio-private' and storage_path=matter_id::text || '/' || id::text
  and quarantine_purged_at is null and size_bytes between 1 and 3145728 and mime_type in ('application/pdf','image/png','image/jpeg')
);
-- Keep registration immutable while another transaction uploads or scans its object.
revoke delete on public.practice_documents from authenticated;
create policy "scanner queue" on public.practice_documents for select to authenticated using (
  private.is_document_scanner() and scan_status in ('pending','error','infected')
);

create policy "upload registered private object" on storage.objects for insert to authenticated with check (
  private.vault_intake_open() and bucket_id='jcstudio-private' and exists (select 1 from public.practice_documents d
    where d.storage_path=d.matter_id::text || '/' || d.id::text and d.storage_path=storage.objects.name and d.uploaded_by=auth.uid() and d.scan_status='pending'
    and private.can_edit_practice_matter(d.matter_id))
);
create policy "read authorised private object" on storage.objects for select to authenticated using (
  bucket_id='jcstudio-private' and exists (select 1 from public.practice_documents d where d.storage_path=d.matter_id::text || '/' || d.id::text and d.storage_path=storage.objects.name and
    ((d.scan_status='clean' and private.can_access_practice_matter(d.matter_id))
       or (d.scan_status in ('pending','infected','error') and private.is_document_scanner())))
);
create policy "scanner discards rejected bytes" on storage.objects for delete to authenticated using (
  bucket_id='jcstudio-private' and private.is_document_scanner() and exists(select 1 from public.practice_documents d
    where d.storage_path=storage.objects.name and d.scan_status in ('infected','error'))
);
create function public.record_document_scan(document_id uuid, verdict text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_document_scanner() or verdict is null or verdict not in ('infected','clean','error') then
    raise exception 'Scan verdict denied';
  end if;
  update public.practice_documents d set scan_status=verdict where d.id=document_id and d.scan_status='pending'
    and (verdict='error' or exists(select 1 from storage.objects o where o.bucket_id=d.storage_bucket and o.name=d.storage_path));
end;
$$;
revoke all on function public.record_document_scan(uuid,text) from public, anon;
grant execute on function public.record_document_scan(uuid,text) to authenticated;

create function public.confirm_quarantine_purge(document_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_document_scanner() then raise exception 'Scanner required'; end if;
  update public.practice_documents d set quarantine_purged_at=now() where d.id=document_id
    and d.scan_status in ('error','infected') and d.quarantine_purged_at is null
    and not exists(select 1 from storage.objects o where o.bucket_id=d.storage_bucket and o.name=d.storage_path);
end;
$$;
revoke all on function public.confirm_quarantine_purge(uuid) from public, anon;
grant execute on function public.confirm_quarantine_purge(uuid) to authenticated;
