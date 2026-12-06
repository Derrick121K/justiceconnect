begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae400000-0000-4000-8000-000000000001','doc-maker@example.invalid',now(),'{}'),
('ae400000-0000-4000-8000-000000000002','doc-reviewer@example.invalid',now(),'{}'),
('ae400000-0000-4000-8000-000000000003','doc-outsider@example.invalid',now(),'{}');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by) values('ae400000-0000-4000-8000-000000000010','Fictional internal document','Test client','ae400000-0000-4000-8000-000000000001','ae400000-0000-4000-8000-000000000001');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('ae400000-0000-4000-8000-000000000010','ae400000-0000-4000-8000-000000000001','manage','ae400000-0000-4000-8000-000000000001'),
('ae400000-0000-4000-8000-000000000010','ae400000-0000-4000-8000-000000000002','manage','ae400000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','ae400000-0000-4000-8000-000000000001',true);
select set_config('jc.doc',public.save_practice_document_version('ae400000-0000-4000-8000-000000000010','internal_memo','Test memorandum','Fictional internal text',null)::text,true);
select set_config('jc.hash',(select content_hash from public.practice_document_versions where id=current_setting('jc.doc')::uuid),true);
do $$begin
 begin perform public.acknowledge_practice_document(current_setting('jc.doc')::uuid,current_setting('jc.hash'),true);raise exception 'Self approval allowed';exception when insufficient_privilege then null;end;
 begin update public.practice_document_versions set body='changed';raise exception 'Version mutable';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae400000-0000-4000-8000-000000000002',true);
do $$begin
 begin perform public.acknowledge_practice_document(current_setting('jc.doc')::uuid,repeat('0',64),true);raise exception 'Wrong hash accepted';exception when invalid_parameter_value then null;end;
end$$;
select public.acknowledge_practice_document(current_setting('jc.doc')::uuid,current_setting('jc.hash'),true);
do $$begin if not exists(select 1 from public.practice_document_acknowledgements where content_hash=current_setting('jc.hash')) then raise exception 'Acknowledgement absent';end if;end$$;
select set_config('request.jwt.claim.sub','ae400000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_document_versions) or exists(select 1 from public.practice_document_acknowledgements) then raise exception 'Cross-matter disclosure';end if;
 begin perform public.save_practice_document_version('ae400000-0000-4000-8000-000000000010','internal_memo','Denied','Unauthorised text',null);raise exception 'Cross-matter write';exception when insufficient_privilege then null;end;
end$$;
rollback;
