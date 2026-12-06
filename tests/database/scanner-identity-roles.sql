begin;
-- Model hosted Data API table grants in this disposable test only.
grant select on public.profiles,public.firm_members to authenticated;
grant insert on public.law_firms,public.practitioners,public.legal_matters to authenticated;
select set_config('jc.test.province',(select id::text from public.provinces order by id limit 1),true);
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae100000-0000-4000-8000-000000000001','machine-boundary@example.invalid',now(),'{}'),
('ae100000-0000-4000-8000-000000000002','human-boundary@example.invalid',now(),'{}');
delete from public.user_roles where user_id='ae100000-0000-4000-8000-000000000001';
insert into private.document_scanners values('ae100000-0000-4000-8000-000000000001');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by) values
('ae100000-0000-4000-8000-000000000010','Fictional boundary matter','Fictional client','ae100000-0000-4000-8000-000000000002','ae100000-0000-4000-8000-000000000002');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('ae100000-0000-4000-8000-000000000010','ae100000-0000-4000-8000-000000000002','edit','ae100000-0000-4000-8000-000000000002');
update private.vault_settings set intake_open=true;
set local role authenticated;
select set_config('request.jwt.claim.sub','ae100000-0000-4000-8000-000000000001',true);
select public.report_scanner_health(true);
do $$begin
 if exists(select 1 from public.profiles where id=auth.uid()) then raise exception 'Scanner can read own human profile';end if;
 begin
  insert into public.law_firms(legal_name,created_by,status,verification_status) values('Fictional denied firm',auth.uid(),'pending','pending');
  raise exception 'Scanner created firm';
 exception when insufficient_privilege then
 if sqlerrm<>'Machine identity cannot write application records' then raise;end if;end;
 begin
  insert into public.practitioners(user_id,practitioner_type,public_name) values(auth.uid(),'attorney','Fictional denied practitioner');
  raise exception 'Scanner created practitioner';
 exception when insufficient_privilege then
 if sqlerrm<>'Machine identity cannot write application records' then raise;end if;end;
 begin
  insert into public.legal_matters(reference_code,client_user_id,title,public_summary,province_id) values('JC-BOUNDARY-DENIED',auth.uid(),'Fictional denied matter','Fictional description for the scanner boundary test.',current_setting('jc.test.province')::smallint);
  raise exception 'Scanner created legal matter';
 exception when insufficient_privilege then
 if sqlerrm<>'Machine identity cannot write application records' then raise;end if;end;
end$$;
select set_config('request.jwt.claim.sub','ae100000-0000-4000-8000-000000000002',true);
do $$begin
 if not exists(select 1 from public.profiles where id=auth.uid()) then raise exception 'Human profile access regressed';end if;
end$$;
insert into public.practice_documents(id,matter_id,uploaded_by,original_filename,storage_path,mime_type,size_bytes) values
('ae100000-0000-4000-8000-000000000020','ae100000-0000-4000-8000-000000000010',auth.uid(),'fiction.pdf','ae100000-0000-4000-8000-000000000010/ae100000-0000-4000-8000-000000000020','application/pdf',8);
insert into storage.objects(bucket_id,name) values('jcstudio-private','ae100000-0000-4000-8000-000000000010/ae100000-0000-4000-8000-000000000020');
select set_config('request.jwt.claim.sub','ae100000-0000-4000-8000-000000000001',true);
do $$begin
 if not exists(select 1 from public.practice_documents where id='ae100000-0000-4000-8000-000000000020') then raise exception 'Scanner queue unavailable';end if;
 if not exists(select 1 from storage.objects where bucket_id='jcstudio-private') then raise exception 'Scanner object unavailable';end if;
end$$;
select public.record_document_scan('ae100000-0000-4000-8000-000000000020','clean');
do $$begin if exists(select 1 from public.practice_documents where id='ae100000-0000-4000-8000-000000000020') then raise exception 'Scanner retains clean queue access';end if;end$$;
select set_config('request.jwt.claim.sub','ae100000-0000-4000-8000-000000000002',true);
do $$begin if not exists(select 1 from storage.objects where bucket_id='jcstudio-private') then raise exception 'Human clean object access regressed';end if;end$$;
rollback;
