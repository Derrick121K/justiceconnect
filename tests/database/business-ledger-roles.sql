begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae100000-0000-4000-8000-000000000001','ledger-maker@example.invalid',now(),'{}'),
('ae100000-0000-4000-8000-000000000002','ledger-checker@example.invalid',now(),'{}'),
('ae100000-0000-4000-8000-000000000003','ledger-outsider@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('ae100000-0000-4000-8000-000000000010','Fictional ledger A','ae100000-0000-4000-8000-000000000001','active','verified'),
('ae100000-0000-4000-8000-000000000011','Fictional ledger B','ae100000-0000-4000-8000-000000000003','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ae100000-0000-4000-8000-000000000010','ae100000-0000-4000-8000-000000000001','owner','active'),
('ae100000-0000-4000-8000-000000000010','ae100000-0000-4000-8000-000000000002','administrator','active'),
('ae100000-0000-4000-8000-000000000011','ae100000-0000-4000-8000-000000000003','owner','active')
on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
set local role authenticated;
select set_config('request.jwt.claim.sub','ae100000-0000-4000-8000-000000000001',true);
select set_config('jc.journal',public.propose_business_journal('ae100000-0000-4000-8000-000000000010',current_date,'CAP-1','Fictional capital contribution','business_bank','capital',123456)::text,true);
do $$begin
 if exists(select 1 from public.business_trial_balance('ae100000-0000-4000-8000-000000000010',current_date)) then raise exception 'Draft affected balance';end if;
 begin perform public.review_business_journal(current_setting('jc.journal')::uuid,'posted','Self approval');raise exception 'Self approval allowed';exception when insufficient_privilege then null;end;
 begin perform public.propose_business_journal('ae100000-0000-4000-8000-000000000010',current_date,'TRUST-1','Invalid trust entry','trust_bank','capital',100);raise exception 'Trust code accepted';exception when check_violation then null;end;
 begin perform public.propose_business_journal('ae100000-0000-4000-8000-000000000010',current_date,'BAD-1','Invalid same account','capital','capital',100);raise exception 'Same account accepted';exception when check_violation then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae100000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_business_journals) then raise exception 'Cross firm journal exposure';end if;
 begin perform public.review_business_journal(current_setting('jc.journal')::uuid,'posted','Cross firm approval');raise exception 'Cross firm approval allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae100000-0000-4000-8000-000000000002',true);
select public.review_business_journal(current_setting('jc.journal')::uuid,'posted','Verified business receipt');
do $$begin
 if (select sum(debit_minor) from public.business_trial_balance('ae100000-0000-4000-8000-000000000010',current_date))<>123456 or (select sum(credit_minor) from public.business_trial_balance('ae100000-0000-4000-8000-000000000010',current_date))<>123456 then raise exception 'Unbalanced posting';end if;
 if not exists(select 1 from public.business_trial_balance('ae100000-0000-4000-8000-000000000010',current_date) where account_code='business_bank' and balance_minor=123456) then raise exception 'Incorrect account balance';end if;
 begin perform public.review_business_journal(current_setting('jc.journal')::uuid,'posted','Duplicate posting');raise exception 'Duplicate posting allowed';exception when invalid_parameter_value then null;end;
 begin update public.practice_business_journals set amount_minor=1;raise exception 'Direct mutation allowed';exception when insufficient_privilege then null;end;
end$$;
rollback;
