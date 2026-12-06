-- Run against an isolated migrated database as its owner.
begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ab000000-0000-4000-8000-000000000001','editor@example.invalid',now(),'{}'),
('ab000000-0000-4000-8000-000000000002','outsider@example.invalid',now(),'{}'),
('ab000000-0000-4000-8000-000000000003','scanner@example.invalid',now(),'{}');
insert into private.document_scanners values ('ab000000-0000-4000-8000-000000000003');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by)
values ('ab000000-0000-4000-8000-000000000010','Fictional matter','Test client','ab000000-0000-4000-8000-000000000001','ab000000-0000-4000-8000-000000000001');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('ab000000-0000-4000-8000-000000000010','ab000000-0000-4000-8000-000000000001','edit','ab000000-0000-4000-8000-000000000001');
update private.vault_settings set intake_open=true;
set local role authenticated;
select set_config('request.jwt.claim.sub','ab000000-0000-4000-8000-000000000001',true);
insert into public.practice_documents(id,matter_id,uploaded_by,original_filename,storage_path,mime_type,size_bytes)
values ('ab000000-0000-4000-8000-000000000020','ab000000-0000-4000-8000-000000000010',auth.uid(),'fiction.pdf',
'ab000000-0000-4000-8000-000000000010/ab000000-0000-4000-8000-000000000020','application/pdf',8);
insert into storage.objects(bucket_id,name) values ('jcstudio-private','ab000000-0000-4000-8000-000000000010/ab000000-0000-4000-8000-000000000020');
do $$begin
 if exists(select 1 from storage.objects where bucket_id='jcstudio-private') then raise exception 'Pending bytes visible'; end if;
 begin
   perform public.record_document_scan('ab000000-0000-4000-8000-000000000020','clean');
   raise exception 'Unexpected verdict permission' using errcode='23514';
 exception when raise_exception then
   if sqlerrm <> 'Scan verdict denied' then raise; end if;
 end;
end$$;
select set_config('request.jwt.claim.sub','ab000000-0000-4000-8000-000000000003',true);
do $$begin if not exists(select 1 from storage.objects where bucket_id='jcstudio-private') then raise exception 'Scanner lacks object';end if;end$$;
select public.record_document_scan('ab000000-0000-4000-8000-000000000020','clean');
select set_config('request.jwt.claim.sub','ab000000-0000-4000-8000-000000000002',true);
do $$begin if exists(select 1 from storage.objects where bucket_id='jcstudio-private') then raise exception 'Outsider saw clean file';end if;end$$;
select set_config('request.jwt.claim.sub','ab000000-0000-4000-8000-000000000001',true);
do $$begin if not exists(select 1 from storage.objects where bucket_id='jcstudio-private') then raise exception 'Editor cannot read clean file';end if;end$$;
rollback;
