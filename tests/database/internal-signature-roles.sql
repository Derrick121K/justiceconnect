begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('aea00000-0000-4000-8000-000000000001','sign-maker@example.invalid',now(),'{}'),
('aea00000-0000-4000-8000-000000000002','sign-reviewer@example.invalid',now(),'{}'),
('aea00000-0000-4000-8000-000000000003','sign-member@example.invalid',now(),'{}'),
('aea00000-0000-4000-8000-000000000004','sign-outsider@example.invalid',now(),'{}');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by) values('aea00000-0000-4000-8000-000000000010','Fictional signature matter','Test client','aea00000-0000-4000-8000-000000000001','aea00000-0000-4000-8000-000000000001');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('aea00000-0000-4000-8000-000000000010','aea00000-0000-4000-8000-000000000001','manage','aea00000-0000-4000-8000-000000000001'),
('aea00000-0000-4000-8000-000000000010','aea00000-0000-4000-8000-000000000002','manage','aea00000-0000-4000-8000-000000000001'),
('aea00000-0000-4000-8000-000000000010','aea00000-0000-4000-8000-000000000003','read','aea00000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','aea00000-0000-4000-8000-000000000001',true);
select set_config('jc.doc',public.save_practice_document_version('aea00000-0000-4000-8000-000000000010','internal_memo','Fictional memorandum','Internal review only',null)::text,true);
select set_config('jc.hash',(select content_hash from public.practice_document_versions where id=current_setting('jc.doc')::uuid),true);
do $$begin
 begin perform public.request_internal_signature(current_setting('jc.doc')::uuid,'aea00000-0000-4000-8000-000000000003',7);raise exception 'Unreviewed request accepted';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','aea00000-0000-4000-8000-000000000002',true);
select public.acknowledge_practice_document(current_setting('jc.doc')::uuid,current_setting('jc.hash'),true);
select set_config('request.jwt.claim.sub','aea00000-0000-4000-8000-000000000001',true);
select set_config('jc.req',public.request_internal_signature(current_setting('jc.doc')::uuid,'aea00000-0000-4000-8000-000000000003',7)::text,true);
select set_config('jc.cancel',public.request_internal_signature(current_setting('jc.doc')::uuid,'aea00000-0000-4000-8000-000000000002',7)::text,true);
select public.respond_internal_signature(current_setting('jc.cancel')::uuid,'cancelled',null,null,false,'Withdrawn request');
do $$begin
 begin perform public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',current_setting('jc.hash'),'Imposter',true,'');raise exception 'Impersonation accepted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','aea00000-0000-4000-8000-000000000003',true);
do $$begin
 begin perform public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',current_setting('jc.hash'),'Test signer',false,'');raise exception 'Missing consent accepted';exception when invalid_parameter_value then null;end;
 begin perform public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',repeat('0',64),'Test signer',true,'');raise exception 'Hash mismatch accepted';exception when invalid_parameter_value then null;end;
end$$;
select public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',current_setting('jc.hash'),'Test signer',true,'');
do $$begin
 if not exists(select 1 from public.practice_signature_outcomes where request_id=current_setting('jc.req')::uuid and decision='signed' and typed_name='Test signer') then raise exception 'Signature evidence absent';end if;
 begin perform public.respond_internal_signature(current_setting('jc.req')::uuid,'declined',current_setting('jc.hash'),null,false,'');raise exception 'Repeat response accepted';exception when invalid_parameter_value then null;end;
 begin update public.practice_signature_outcomes set typed_name='Changed';raise exception 'Signature mutable';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','aea00000-0000-4000-8000-000000000002',true);
do $$begin
 begin perform public.respond_internal_signature(current_setting('jc.cancel')::uuid,'signed',current_setting('jc.hash'),'Reviewer',true,'');raise exception 'Cancelled request signed';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','aea00000-0000-4000-8000-000000000004',true);
do $$begin
 if exists(select 1 from public.practice_signature_requests) or exists(select 1 from public.practice_signature_outcomes) then raise exception 'Signature evidence disclosed';end if;
 begin perform public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',current_setting('jc.hash'),'Outsider',true,'');raise exception 'Outside signature accepted';exception when insufficient_privilege then null;end;
end$$;
rollback;
