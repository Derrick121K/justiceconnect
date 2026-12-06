begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae600000-0000-4000-8000-000000000001','close-maker@example.invalid',now(),'{}'),
('ae600000-0000-4000-8000-000000000002','close-checker@example.invalid',now(),'{}'),
('ae600000-0000-4000-8000-000000000003','close-other@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values('ae600000-0000-4000-8000-000000000010','Fictional closure practice','ae600000-0000-4000-8000-000000000001','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ae600000-0000-4000-8000-000000000010','ae600000-0000-4000-8000-000000000001','owner','active'),
('ae600000-0000-4000-8000-000000000010','ae600000-0000-4000-8000-000000000002','administrator','active') on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
set local role authenticated;
select set_config('request.jwt.claim.sub','ae600000-0000-4000-8000-000000000001',true);
select set_config('jc.d',((now() at time zone 'Africa/Johannesburg')::date)::text,true);
select set_config('jc.j',public.propose_business_journal('ae600000-0000-4000-8000-000000000010',current_setting('jc.d')::date,'CAP-1','Fictional capital contribution','business_bank','capital',5000)::text,true);
select set_config('jc.l',public.record_bank_line('ae600000-0000-4000-8000-000000000010','business_bank',current_setting('jc.d')::date,'LINE-1',5000)::text,true);
select set_config('request.jwt.claim.sub','ae600000-0000-4000-8000-000000000002',true);
select public.review_business_journal(current_setting('jc.j')::uuid,'posted','Verified capital');
select set_config('request.jwt.claim.sub','ae600000-0000-4000-8000-000000000001',true);
select set_config('jc.c',public.record_bank_comparison('ae600000-0000-4000-8000-000000000010','business_bank',current_setting('jc.d')::date,'STMT-1',5000)::text,true);
do $$begin
 begin perform public.close_bank_period(current_setting('jc.c')::uuid,'Self closure');raise exception 'Self closure allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae600000-0000-4000-8000-000000000002',true);
do $$begin
 begin perform public.close_bank_period(current_setting('jc.c')::uuid,'Unmatched line');raise exception 'Unmatched closure allowed';exception when invalid_parameter_value then null;end;
end$$;
select public.match_bank_line(current_setting('jc.l')::uuid,current_setting('jc.j')::uuid,'Verified exact match');
select public.close_bank_period(current_setting('jc.c')::uuid,'Independent cumulative review');
do $$begin
 if not exists(select 1 from public.practice_bank_period_closures where closing_minor=5000 and matched_count=1) then raise exception 'Close record missing';end if;
 begin perform public.record_bank_line('ae600000-0000-4000-8000-000000000010','business_bank',current_setting('jc.d')::date,'LATE-LINE',100);raise exception 'Closed date bank line accepted';exception when invalid_parameter_value then null;end;
 begin perform public.propose_business_journal('ae600000-0000-4000-8000-000000000010',current_setting('jc.d')::date,'LATE-J','Fictional late entry','business_bank','capital',100);raise exception 'Closed date journal accepted';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae600000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_bank_period_closures) then raise exception 'Cross firm closure exposure';end if;
 begin perform public.close_bank_period(current_setting('jc.c')::uuid,'Other firm');raise exception 'Cross firm closure allowed';exception when insufficient_privilege then null;end;
end$$;
rollback;
