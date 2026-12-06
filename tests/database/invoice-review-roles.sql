begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('af000000-0000-4000-8000-000000000001','invoice-creator@example.invalid',now(),'{}'),
('af000000-0000-4000-8000-000000000002','invoice-reviewer@example.invalid',now(),'{}'),
('af000000-0000-4000-8000-000000000003','invoice-outsider@example.invalid',now(),'{}');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by)
values ('af000000-0000-4000-8000-000000000010','Fictional invoice review','Test client','af000000-0000-4000-8000-000000000001','af000000-0000-4000-8000-000000000001');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('af000000-0000-4000-8000-000000000010','af000000-0000-4000-8000-000000000001','manage','af000000-0000-4000-8000-000000000001'),
('af000000-0000-4000-8000-000000000010','af000000-0000-4000-8000-000000000002','manage','af000000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','af000000-0000-4000-8000-000000000001',true);
select set_config('jc.test_invoice',public.create_practice_invoice_draft('af000000-0000-4000-8000-000000000010','[{"description":"Test service","quantity":"2","unit_minor":"500"}]',0,null)::text,true);
do $$begin
 begin perform public.review_practice_invoice(current_setting('jc.test_invoice')::uuid,'approved','Own approval not allowed');raise exception 'Self approval allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','af000000-0000-4000-8000-000000000003',true);
do $$begin
 begin perform public.review_practice_invoice(current_setting('jc.test_invoice')::uuid,'approved','Outsider approval');raise exception 'Unrelated approval allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','af000000-0000-4000-8000-000000000002',true);
select public.review_practice_invoice(current_setting('jc.test_invoice')::uuid,'approved','Reviewed fees and arithmetic');
do $$begin
 if not exists(select 1 from public.practice_invoice_reviews where invoice_id=current_setting('jc.test_invoice')::uuid and decision='approved' and reviewed_total_minor=1000) then raise exception 'Review missing';end if;
 if not exists(select 1 from public.practice_invoices where id=current_setting('jc.test_invoice')::uuid and status='draft' and issue_date is null) then raise exception 'Review issued invoice';end if;
 begin perform public.review_practice_invoice(current_setting('jc.test_invoice')::uuid,'rejected','Repeated review attempt');raise exception 'Repeat review allowed';exception when invalid_parameter_value then null;end;
 begin update public.practice_invoice_reviews set decision='rejected';raise exception 'Direct review mutation allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','af000000-0000-4000-8000-000000000003',true);
do $$begin if exists(select 1 from public.practice_invoice_reviews) then raise exception 'Cross matter review disclosure';end if;end$$;
rollback;
