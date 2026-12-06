begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae300000-0000-4000-8000-000000000001','trust-maker@example.invalid',now(),'{}'),
('ae300000-0000-4000-8000-000000000002','trust-reviewer@example.invalid',now(),'{}'),
('ae300000-0000-4000-8000-000000000003','trust-other@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('ae300000-0000-4000-8000-000000000010','Fictional trust practice','ae300000-0000-4000-8000-000000000001','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ae300000-0000-4000-8000-000000000010','ae300000-0000-4000-8000-000000000001','owner','active'),
('ae300000-0000-4000-8000-000000000010','ae300000-0000-4000-8000-000000000002','administrator','active') on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
insert into public.practice_matters(id,firm_id,title,client_name,responsible_user_id,created_by) values
('ae300000-0000-4000-8000-000000000020','ae300000-0000-4000-8000-000000000010','Fictional trust matter','Test client','ae300000-0000-4000-8000-000000000001','ae300000-0000-4000-8000-000000000001'),
('ae300000-0000-4000-8000-000000000021','ae300000-0000-4000-8000-000000000010','Unfunded trust matter','Test client B','ae300000-0000-4000-8000-000000000001','ae300000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','ae300000-0000-4000-8000-000000000001',true);
do $$begin
 begin perform public.propose_trust_entry('ae300000-0000-4000-8000-000000000020','receipt',(now() at time zone 'Africa/Johannesburg')::date,'R-1',null,null,10000);raise exception 'Trust enabled by default';exception when insufficient_privilege then null;end;
end$$;
reset role;
update private.trust_pilot_settings set enabled=true;
set local role authenticated;
select set_config('jc.t1',public.propose_trust_entry('ae300000-0000-4000-8000-000000000020','receipt',(now() at time zone 'Africa/Johannesburg')::date,'R-1',null,null,10000)::text,true);
select set_config('jc.t2',public.propose_trust_entry('ae300000-0000-4000-8000-000000000020','investment_86_4',(now() at time zone 'Africa/Johannesburg')::date,'I-1','INV-1','Instruction 1',6000)::text,true);
select set_config('jc.t3',public.propose_trust_entry('ae300000-0000-4000-8000-000000000021','disbursement',(now() at time zone 'Africa/Johannesburg')::date,'D-1',null,null,1)::text,true);
select set_config('jc.t4',public.propose_trust_entry('ae300000-0000-4000-8000-000000000020','redemption_86_4',(now() at time zone 'Africa/Johannesburg')::date,'I-2','INV-1',null,2000)::text,true);
do $$begin
 begin perform public.review_trust_entry(current_setting('jc.t1')::uuid,'posted','Self approval');raise exception 'Self approval allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae300000-0000-4000-8000-000000000002',true);
select public.review_trust_entry(current_setting('jc.t1')::uuid,'posted','Fictional receipt verified');
select public.review_trust_entry(current_setting('jc.t2')::uuid,'posted','Fictional instruction checked');
select public.review_trust_entry(current_setting('jc.t4')::uuid,'posted','Fictional redemption checked');
do $$begin
 begin perform public.review_trust_entry(current_setting('jc.t3')::uuid,'posted','Other client funds');raise exception 'Cross-matter overdraft allowed';exception when invalid_parameter_value then null;end;
 if not exists(select 1 from public.trust_principal_balances('ae300000-0000-4000-8000-000000000010',(now() at time zone 'Africa/Johannesburg')::date) where bank_minor=6000 and invested_minor=4000 and liability_minor=10000) then raise exception 'Principal balances incorrect';end if;
 if exists(select 1 from public.business_trial_balance('ae300000-0000-4000-8000-000000000010',(now() at time zone 'Africa/Johannesburg')::date)) then raise exception 'Trust affected business balance';end if;
end$$;
select public.record_bank_comparison('ae300000-0000-4000-8000-000000000010','trust_bank',(now() at time zone 'Africa/Johannesburg')::date,'STMT-1',6100);
do $$begin if not exists(select 1 from public.practice_bank_comparisons where book_minor=6000 and difference_minor=100) then raise exception 'Comparison mismatch';end if;end$$;
select set_config('request.jwt.claim.sub','ae300000-0000-4000-8000-000000000003',true);
do $$begin if exists(select 1 from public.practice_trust_entries) or exists(select 1 from public.practice_bank_comparisons) then raise exception 'Cross-tenant disclosure';end if;end$$;

select set_config('request.jwt.claim.sub','ae300000-0000-4000-8000-000000000001',true);
select set_config('jc.i4',public.record_trust_interest('ae300000-0000-4000-8000-000000000010','86_4',current_setting('jc.t2')::uuid,(now() at time zone 'Africa/Johannesburg')::date,'INT-4',10003)::text,true);
select set_config('jc.i2',public.record_trust_interest('ae300000-0000-4000-8000-000000000010','86_2',null,(now() at time zone 'Africa/Johannesburg')::date,'INT-2',10003)::text,true);
select public.record_trust_interest('ae300000-0000-4000-8000-000000000010','86_3',null,(now() at time zone 'Africa/Johannesburg')::date,'INT-3',10003);
select public.record_trust_coverage('ae300000-0000-4000-8000-000000000010',(now() at time zone 'Africa/Johannesburg')::date,'Fictional bank evidence',5900,4000);
do $$begin
 if not exists(select 1 from public.practice_trust_interest where id=current_setting('jc.i4')::uuid and fund_minor=500 and beneficiary_minor=9503) then raise exception '86(4) split incorrect';end if;
 if (select count(*) from public.practice_trust_interest where section_code in ('86_2','86_3') and fund_minor=10003 and beneficiary_minor=0)<>2 then raise exception 'Fund allocation incorrect';end if;
 if not exists(select 1 from public.practice_trust_coverage_checks where creditor_minor=10000 and difference_minor=-100) then raise exception 'Shortfall not detected';end if;
 begin perform public.review_trust_interest(current_setting('jc.i4')::uuid,'verified','Own review');raise exception 'Self review accepted';exception when insufficient_privilege then null;end;
 begin perform public.record_trust_interest('ae300000-0000-4000-8000-000000000010','86_4',current_setting('jc.t1')::uuid,(now() at time zone 'Africa/Johannesburg')::date,'INVALID',100);raise exception 'Non-investment accepted';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae300000-0000-4000-8000-000000000002',true);
select public.review_trust_interest(current_setting('jc.i4')::uuid,'verified','Fictional statement verified');
do $$begin
 if not exists(select 1 from public.practice_trust_interest_reviews where interest_id=current_setting('jc.i4')::uuid and decision='verified') then raise exception 'Review missing';end if;
 if not exists(select 1 from public.trust_principal_balances('ae300000-0000-4000-8000-000000000010',(now() at time zone 'Africa/Johannesburg')::date) where bank_minor=6000 and invested_minor=4000 and liability_minor=10000) then raise exception 'Interest changed spendable principal';end if;
 begin perform public.review_trust_interest(current_setting('jc.i4')::uuid,'verified','Duplicate review');raise exception 'Duplicate allowed';exception when unique_violation then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae300000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_trust_interest) or exists(select 1 from public.practice_trust_interest_reviews) or exists(select 1 from public.practice_trust_coverage_checks) then raise exception 'Cross-firm interest exposure';end if;
end$$;

rollback;
