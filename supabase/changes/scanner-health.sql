begin;
-- Scanner reports are operational evidence, not proof of independent malware certification.
create table private.document_scanner_health(
 scanner_id uuid primary key references private.document_scanners(user_id) on delete cascade,
 healthy boolean not null,
 checked_at timestamptz not null default now()
);
alter table private.document_scanner_health enable row level security;
revoke all on private.document_scanner_health from public,anon,authenticated;
create function private.scanner_recently_healthy(target_scanner uuid default null)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.document_scanner_health h
 join private.document_scanners s on s.user_id=h.scanner_id
 join public.profiles p on p.id=h.scanner_id
 where h.healthy and h.checked_at>now()-interval '15 minutes'
 and p.status='active' and (target_scanner is null or h.scanner_id=target_scanner))
$$;
revoke all on function private.scanner_recently_healthy(uuid) from public,anon,authenticated;
create or replace function private.vault_intake_open()
returns boolean language sql stable security definer set search_path='' as $$
 select coalesce((select intake_open from private.vault_settings where singleton),false)
 and private.scanner_recently_healthy()
$$;
create function private.report_scanner_health(self_test_passed boolean)
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not private.is_document_scanner()
 or not exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')
 or self_test_passed is null then raise exception 'Scanner health reporting denied' using errcode='42501';end if;
 insert into private.document_scanner_health(scanner_id,healthy,checked_at) values(auth.uid(),self_test_passed,now())
 on conflict(scanner_id) do update set healthy=excluded.healthy,checked_at=excluded.checked_at;
end;$$;
create function public.report_scanner_health(self_test_passed boolean)
returns void language sql security invoker set search_path='' as $$select private.report_scanner_health(self_test_passed)$$;
revoke all on function private.report_scanner_health(boolean),public.report_scanner_health(boolean) from public,anon,authenticated;
grant execute on function private.report_scanner_health(boolean),public.report_scanner_health(boolean) to authenticated;
-- Move legacy scanner-only privileged operations out of the exposed API schema.
alter function public.record_document_scan(uuid,text) set schema private;
create or replace function private.record_document_scan(document_id uuid,verdict text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not private.is_document_scanner()
 or not exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')
 or verdict is null or verdict not in ('infected','clean','error')
 or (verdict='clean' and not private.scanner_recently_healthy(auth.uid()))
 then raise exception 'Scan verdict denied' using errcode='42501';end if;
 update public.practice_documents d set scan_status=verdict
 where d.id=document_id and d.scan_status='pending' and d.storage_bucket='jcstudio-private'
 and d.storage_path=d.matter_id::text||'/'||d.id::text
 and (verdict='error' or exists(select 1 from storage.objects o where o.bucket_id=d.storage_bucket and o.name=d.storage_path));
end;$$;
alter function public.confirm_quarantine_purge(uuid) set schema private;
create or replace function private.confirm_quarantine_purge(document_id uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not private.is_document_scanner()
 or not exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')
 then raise exception 'Scanner required' using errcode='42501';end if;
 update public.practice_documents d set quarantine_purged_at=now() where d.id=document_id
 and d.scan_status in ('error','infected') and d.quarantine_purged_at is null
 and d.storage_bucket='jcstudio-private' and d.storage_path=d.matter_id::text||'/'||d.id::text
 and not exists(select 1 from storage.objects o where o.bucket_id=d.storage_bucket and o.name=d.storage_path);
end;$$;
create function public.record_document_scan(document_id uuid,verdict text)
returns void language sql security invoker set search_path='' as $$select private.record_document_scan(document_id,verdict)$$;
create function public.confirm_quarantine_purge(document_id uuid)
returns void language sql security invoker set search_path='' as $$select private.confirm_quarantine_purge(document_id)$$;
revoke all on function private.record_document_scan(uuid,text),private.confirm_quarantine_purge(uuid),public.record_document_scan(uuid,text),public.confirm_quarantine_purge(uuid) from public,anon,authenticated;
grant execute on function private.record_document_scan(uuid,text),private.confirm_quarantine_purge(uuid),public.record_document_scan(uuid,text),public.confirm_quarantine_purge(uuid) to authenticated;
create function private.vault_security_summary()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 if not private.is_super_admin()
 or coalesce(auth.jwt()->>'aal','')<>'aal2'
 or not exists(select 1 from auth.sessions s where s.id::text=auth.jwt()->>'session_id' and s.user_id=auth.uid())
 or not exists(select 1 from auth.mfa_factors f where f.user_id=auth.uid() and f.status='verified')
 or not exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')
 then raise exception 'Security overview denied' using errcode='42501';end if;
 select jsonb_build_object(
 'manual_intake_enabled',coalesce((select intake_open from private.vault_settings where singleton),false),
 'effective_intake_enabled',private.vault_intake_open(),
 'scanner_ready',private.scanner_recently_healthy(),
 'last_report_at',(select max(checked_at) from private.document_scanner_health),
 'pending',count(*) filter(where scan_status='pending'),
 'pending_over_hour',count(*) filter(where scan_status='pending' and created_at<now()-interval '1 hour'),
 'infected',count(*) filter(where scan_status='infected'),
 'scan_errors',count(*) filter(where scan_status='error'),
 'rejected_not_purged',count(*) filter(where scan_status in ('error','infected') and quarantine_purged_at is null)
 ) into result from public.practice_documents where storage_bucket='jcstudio-private';
 return result;
end;$$;
create function public.vault_security_summary() returns jsonb language sql security invoker set search_path='' as $$select private.vault_security_summary()$$;
revoke all on function private.vault_security_summary(),public.vault_security_summary() from public,anon,authenticated;
grant execute on function private.vault_security_summary(),public.vault_security_summary() to authenticated;
commit;
