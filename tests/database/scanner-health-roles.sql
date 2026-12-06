begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('aee00000-0000-4000-8000-000000000001','health-editor@example.invalid',now(),'{}'),
('aee00000-0000-4000-8000-000000000002','health-scanner@example.invalid',now(),'{}'),
('aee00000-0000-4000-8000-000000000003','health-admin@example.invalid',now(),'{}');
insert into private.document_scanners values('aee00000-0000-4000-8000-000000000002');
insert into public.user_roles(user_id,role) values('aee00000-0000-4000-8000-000000000003','super_admin');
insert into auth.sessions(id,user_id) values('aee00000-0000-4000-8000-000000000013','aee00000-0000-4000-8000-000000000003');
insert into auth.mfa_factors(id,user_id,status) values('aee00000-0000-4000-8000-000000000023','aee00000-0000-4000-8000-000000000003','verified');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by) values('aee00000-0000-4000-8000-000000000010','Fictional scanner test','Fictional client','aee00000-0000-4000-8000-000000000001','aee00000-0000-4000-8000-000000000001');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values('aee00000-0000-4000-8000-000000000010','aee00000-0000-4000-8000-000000000001','edit','aee00000-0000-4000-8000-000000000001');
update private.vault_settings set intake_open=true;
set local role authenticated;
select set_config('request.jwt.claim.sub','aee00000-0000-4000-8000-000000000001',true);
do $$begin
 if private.vault_intake_open() then raise exception 'Intake opened without healthy scanner';end if;
 begin perform public.report_scanner_health(true);raise exception 'Editor impersonated scanner';exception when insufficient_privilege then null;end;
 begin perform public.vault_security_summary();raise exception 'Editor accessed global security summary';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','aee00000-0000-4000-8000-000000000002',true);
select public.report_scanner_health(true);
select set_config('request.jwt.claim.sub','aee00000-0000-4000-8000-000000000001',true);
do $$begin if not private.vault_intake_open() then raise exception 'Healthy intake denied';end if;end$$;
insert into public.practice_documents(id,matter_id,uploaded_by,original_filename,storage_path,mime_type,size_bytes) values
('aee00000-0000-4000-8000-000000000020','aee00000-0000-4000-8000-000000000010',auth.uid(),'fiction.pdf','aee00000-0000-4000-8000-000000000010/aee00000-0000-4000-8000-000000000020','application/pdf',8);
insert into storage.objects(bucket_id,name) values('jcstudio-private','aee00000-0000-4000-8000-000000000010/aee00000-0000-4000-8000-000000000020');
reset role;
update private.document_scanner_health set checked_at=now()-interval '16 minutes';
set local role authenticated;
select set_config('request.jwt.claim.sub','aee00000-0000-4000-8000-000000000002',true);
do $$begin
 if private.vault_intake_open() then raise exception 'Stale scanner opened intake';end if;
 begin perform public.record_document_scan('aee00000-0000-4000-8000-000000000020','clean');raise exception 'Stale scanner released file';exception when insufficient_privilege then null;end;
end$$;
select public.report_scanner_health(true);
select public.record_document_scan('aee00000-0000-4000-8000-000000000020','clean');
select public.report_scanner_health(false);
do $$begin if private.vault_intake_open() then raise exception 'Unhealthy scanner opened intake';end if;end$$;
select set_config('request.jwt.claim.sub','aee00000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims','{"aal":"aal1","session_id":"aee00000-0000-4000-8000-000000000013"}',true);
do $$begin begin perform public.vault_security_summary();raise exception 'AAL1 admin accessed summary';exception when insufficient_privilege then null;end;end$$;
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aee00000-0000-4000-8000-000000000013"}',true);
do $$begin if public.vault_security_summary()->>'scanner_ready'<>'false' then raise exception 'Unhealthy state not reflected';end if;end$$;
reset role;
update private.vault_settings set intake_open=false;
set local role authenticated;
select set_config('request.jwt.claim.sub','aee00000-0000-4000-8000-000000000002',true);
select public.report_scanner_health(true);
do $$begin if private.vault_intake_open() then raise exception 'Heartbeat bypassed manual closure';end if;end$$;
rollback;
