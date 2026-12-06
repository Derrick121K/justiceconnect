begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae900000-0000-4000-8000-000000000001','template-maker@example.invalid',now(),'{}'),
('ae900000-0000-4000-8000-000000000002','template-reviewer@example.invalid',now(),'{}'),
('ae900000-0000-4000-8000-000000000003','template-outsider@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('ae900000-0000-4000-8000-000000000010','Fictional Template Firm','ae900000-0000-4000-8000-000000000001','active','verified'),
('ae900000-0000-4000-8000-000000000011','Other Firm','ae900000-0000-4000-8000-000000000003','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ae900000-0000-4000-8000-000000000010','ae900000-0000-4000-8000-000000000001','owner','active'),
('ae900000-0000-4000-8000-000000000010','ae900000-0000-4000-8000-000000000002','administrator','active'),
('ae900000-0000-4000-8000-000000000011','ae900000-0000-4000-8000-000000000003','owner','active')
on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
insert into public.practice_matters(id,firm_id,title,client_name,responsible_user_id,created_by) values
('ae900000-0000-4000-8000-000000000020','ae900000-0000-4000-8000-000000000010','Fictional case','Client {{firm_name}}','ae900000-0000-4000-8000-000000000001','ae900000-0000-4000-8000-000000000001'),
('ae900000-0000-4000-8000-000000000021','ae900000-0000-4000-8000-000000000011','Other case','Other client','ae900000-0000-4000-8000-000000000003','ae900000-0000-4000-8000-000000000003');
set local role authenticated;
select set_config('request.jwt.claim.sub','ae900000-0000-4000-8000-000000000001',true);
select set_config('jc.tpl',public.create_firm_template('ae900000-0000-4000-8000-000000000010','client_update','Case update','Fictional letterhead','Dear {{client_name}}. Matter {{matter_title}}.',null)::text,true);
do $$begin
 begin perform public.create_firm_template('ae900000-0000-4000-8000-000000000010','client_update','Bad template','','{{unknown}}',null);raise exception 'Unknown token accepted';exception when invalid_parameter_value then null;end;
 begin perform public.review_firm_template(current_setting('jc.tpl')::uuid,'approved','Self review');raise exception 'Self review accepted';exception when insufficient_privilege then null;end;
 begin perform public.generate_matter_document('ae900000-0000-4000-8000-000000000020',current_setting('jc.tpl')::uuid,null);raise exception 'Unapproved template accepted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae900000-0000-4000-8000-000000000002',true);
select public.review_firm_template(current_setting('jc.tpl')::uuid,'approved','Reviewed fictional wording');
select set_config('request.jwt.claim.sub','ae900000-0000-4000-8000-000000000001',true);
select set_config('jc.generated',public.generate_matter_document('ae900000-0000-4000-8000-000000000020',current_setting('jc.tpl')::uuid,null)::text,true);
do $$begin
 if not exists(select 1 from public.practice_document_versions where id=current_setting('jc.generated')::uuid and body like '%Dear Client {{firm_name}}. Matter Fictional case.%') then raise exception 'Single pass generation failed';end if;
 if not exists(select 1 from public.practice_document_generation where version_id=current_setting('jc.generated')::uuid) then raise exception 'Provenance absent';end if;
end$$;
select set_config('request.jwt.claim.sub','ae900000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_firm_templates) or exists(select 1 from public.practice_document_generation) then raise exception 'Cross firm exposure';end if;
 begin perform public.generate_matter_document('ae900000-0000-4000-8000-000000000021',current_setting('jc.tpl')::uuid,null);raise exception 'Cross firm generation';exception when insufficient_privilege then null;end;
end$$;
rollback;
