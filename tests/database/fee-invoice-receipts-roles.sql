begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae200000-0000-4000-8000-000000000001','invoice-maker@example.invalid',now(),'{}'),
('ae200000-0000-4000-8000-000000000002','invoice-checker@example.invalid',now(),'{}'),
('ae200000-0000-4000-8000-000000000003','invoice-outside@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('ae200000-0000-4000-8000-000000000010','Fictional invoice firm','ae200000-0000-4000-8000-000000000001','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ae200000-0000-4000-8000-000000000010','ae200000-0000-4000-8000-000000000001','owner','active'),
('ae200000-0000-4000-8000-000000000010','ae200000-0000-4000-8000-000000000002','administrator','active')
on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
insert into public.practice_matters(id,firm_id,title,client_name,responsible_user_id,created_by) values
('ae200000-0000-4000-8000-000000000020','ae200000-0000-4000-8000-000000000010','Fictional fee matter','Test client','ae200000-0000-4000-8000-000000000001','ae200000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','ae200000-0000-4000-8000-000000000001',true);
select set_config('jc.inv',public.create_practice_invoice_draft('ae200000-0000-4000-8000-000000000020','[{"description":"Test fee","quantity":"1","unit_minor":"10000"}]',0,null)::text,true);
do $$begin
 begin perform public.issue_practice_fee_invoice(current_setting('jc.inv')::uuid);raise exception 'Creator issued invoice';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae200000-0000-4000-8000-000000000002',true);
do $$begin
 begin perform public.issue_practice_fee_invoice(current_setting('jc.inv')::uuid);raise exception 'Unapproved issuance';exception when invalid_parameter_value then null;end;
end$$;
select public.review_practice_invoice(current_setting('jc.inv')::uuid,'approved','Fictional fees approved');
select public.issue_practice_fee_invoice(current_setting('jc.inv')::uuid);
select set_config('request.jwt.claim.sub','ae200000-0000-4000-8000-000000000001',true);
select set_config('jc.r1',public.propose_business_receipt(current_setting('jc.inv')::uuid,'BANK-1',(now() at time zone 'Africa/Johannesburg')::date,6000)::text,true);
select set_config('jc.r2',public.propose_business_receipt(current_setting('jc.inv')::uuid,'BANK-2',(now() at time zone 'Africa/Johannesburg')::date,6000)::text,true);
do $$begin
 begin perform public.review_business_receipt(current_setting('jc.r1')::uuid,'allocated','Own approval denied');raise exception 'Self approval';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae200000-0000-4000-8000-000000000002',true);
select public.review_business_receipt(current_setting('jc.r1')::uuid,'allocated','Verified statement reference');
do $$begin
 if not exists(select 1 from public.practice_invoices where id=current_setting('jc.inv')::uuid and status='partially_paid') then raise exception 'Partial allocation missing';end if;
 begin perform public.review_business_receipt(current_setting('jc.r2')::uuid,'allocated','Over allocation denied');raise exception 'Over allocation allowed';exception when invalid_parameter_value then null;end;
end$$;
select public.review_business_receipt(current_setting('jc.r2')::uuid,'rejected','Exceeds outstanding balance');
select set_config('request.jwt.claim.sub','ae200000-0000-4000-8000-000000000001',true);
select set_config('jc.r3',public.propose_business_receipt(current_setting('jc.inv')::uuid,'BANK-3',(now() at time zone 'Africa/Johannesburg')::date,4000)::text,true);
select set_config('request.jwt.claim.sub','ae200000-0000-4000-8000-000000000002',true);
select public.review_business_receipt(current_setting('jc.r3')::uuid,'allocated','Verified final business receipt');
do $$begin
 if not exists(select 1 from public.practice_invoices where id=current_setting('jc.inv')::uuid and status='paid') then raise exception 'Paid status missing';end if;
 if not exists(select 1 from public.business_trial_balance('ae200000-0000-4000-8000-000000000010',(now() at time zone 'Africa/Johannesburg')::date) where account_code='accounts_receivable' and balance_minor=0) then raise exception 'Receivable not cleared';end if;
 if not exists(select 1 from public.business_trial_balance('ae200000-0000-4000-8000-000000000010',(now() at time zone 'Africa/Johannesburg')::date) where account_code='business_bank' and balance_minor=10000) then raise exception 'Bank journal incorrect';end if;
end$$;
select set_config('request.jwt.claim.sub','ae200000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_business_receipts) or exists(select 1 from public.practice_invoice_issuances) then raise exception 'Cross-tenant finance disclosure';end if;
 begin perform public.issue_practice_fee_invoice(current_setting('jc.inv')::uuid);raise exception 'Unrelated issuance allowed';exception when insufficient_privilege then null;end;
end$$;
rollback;
