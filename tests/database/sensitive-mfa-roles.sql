begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('aed00000-0000-4000-8000-000000000001','finance-maker@example.invalid',now(),'{}'),
('aed00000-0000-4000-8000-000000000002','finance-reviewer@example.invalid',now(),'{}'),
('aed00000-0000-4000-8000-000000000003','finance-outsider@example.invalid',now(),'{}');
insert into auth.sessions(id,user_id) values
('aed00000-0000-4000-8000-000000000011','aed00000-0000-4000-8000-000000000002'),
('aed00000-0000-4000-8000-000000000012','aed00000-0000-4000-8000-000000000001'),
('aed00000-0000-4000-8000-000000000013','aed00000-0000-4000-8000-000000000003');
insert into auth.mfa_factors(id,user_id,status) values
('aed00000-0000-4000-8000-000000000021','aed00000-0000-4000-8000-000000000002','verified'),
('aed00000-0000-4000-8000-000000000022','aed00000-0000-4000-8000-000000000001','verified'),
('aed00000-0000-4000-8000-000000000023','aed00000-0000-4000-8000-000000000003','verified');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by)
values ('aed00000-0000-4000-8000-000000000030','Fictional sensitive matter','Test client','aed00000-0000-4000-8000-000000000001','aed00000-0000-4000-8000-000000000001');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('aed00000-0000-4000-8000-000000000030','aed00000-0000-4000-8000-000000000001','manage','aed00000-0000-4000-8000-000000000001'),
('aed00000-0000-4000-8000-000000000030','aed00000-0000-4000-8000-000000000002','manage','aed00000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','aed00000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"aal":"aal1","session_id":"aed00000-0000-4000-8000-000000000012"}',true);
select set_config('jc.inv',public.create_practice_invoice_draft('aed00000-0000-4000-8000-000000000030','[{"description":"Fictional service","quantity":"1","unit_minor":"500"}]',0,null)::text,true);
select set_config('jc.doc',public.save_practice_document_version('aed00000-0000-4000-8000-000000000030','internal_memo','Fictional memo','Internal test text',null)::text,true);
select set_config('jc.hash',(select content_hash from public.practice_document_versions where id=current_setting('jc.doc')::uuid),true);
select set_config('request.jwt.claim.sub','aed00000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"aal":"aal1","session_id":"aed00000-0000-4000-8000-000000000011"}',true);
do $$begin
 if public.sensitive_session_verified() then raise exception 'AAL1 accepted';end if;
 begin perform public.review_practice_invoice(current_setting('jc.inv')::uuid,'approved','AAL1 invoice review');raise exception 'Unverified approval accepted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aed00000-0000-4000-8000-000000000011"}',true);
select public.review_practice_invoice(current_setting('jc.inv')::uuid,'approved','MFA reviewed invoice');
select public.acknowledge_practice_document(current_setting('jc.doc')::uuid,current_setting('jc.hash'),true);
select set_config('request.jwt.claim.sub','aed00000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"aal":"aal1","session_id":"aed00000-0000-4000-8000-000000000012"}',true);
do $$begin
 begin perform public.request_internal_signature(current_setting('jc.doc')::uuid,'aed00000-0000-4000-8000-000000000002',7);raise exception 'Unverified request accepted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aed00000-0000-4000-8000-000000000012"}',true);
select set_config('jc.req',public.request_internal_signature(current_setting('jc.doc')::uuid,'aed00000-0000-4000-8000-000000000002',7)::text,true);
select set_config('request.jwt.claim.sub','aed00000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aed00000-0000-4000-8000-000000000013"}',true);
do $$begin
 begin perform public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',current_setting('jc.hash'),'Outsider',true,'');raise exception 'MFA bypassed matter authorization';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','aed00000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"aal":"aal1","session_id":"aed00000-0000-4000-8000-000000000011"}',true);
do $$begin
 begin perform public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',current_setting('jc.hash'),'Fictional signer',true,'');raise exception 'AAL1 signing accepted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aed00000-0000-4000-8000-000000000011"}',true);
select public.respond_internal_signature(current_setting('jc.req')::uuid,'signed',current_setting('jc.hash'),'Fictional signer',true,'');
do $$begin
 if not exists(select 1 from public.practice_signature_outcomes where request_id=current_setting('jc.req')::uuid and decision='signed') then raise exception 'Verified signing failed';end if;
end$$;
rollback;
