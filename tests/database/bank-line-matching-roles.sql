begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae500000-0000-4000-8000-000000000001','bank-maker@example.invalid',now(),'{}'),
('ae500000-0000-4000-8000-000000000002','bank-reviewer@example.invalid',now(),'{}'),
('ae500000-0000-4000-8000-000000000003','bank-other@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values('ae500000-0000-4000-8000-000000000010','Fictional bank practice','ae500000-0000-4000-8000-000000000001','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ae500000-0000-4000-8000-000000000010','ae500000-0000-4000-8000-000000000001','owner','active'),
('ae500000-0000-4000-8000-000000000010','ae500000-0000-4000-8000-000000000002','administrator','active') on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
set local role authenticated;
select set_config('request.jwt.claim.sub','ae500000-0000-4000-8000-000000000001',true);
select set_config('jc.j',public.propose_business_journal('ae500000-0000-4000-8000-000000000010',(now() at time zone 'Africa/Johannesburg')::date,'CAP','Fictional capital','business_bank','capital',12345)::text,true);
select set_config('jc.l',public.record_bank_line('ae500000-0000-4000-8000-000000000010','business_bank',(now() at time zone 'Africa/Johannesburg')::date,'BANK-L1',12345)::text,true);
select set_config('jc.bad',public.record_bank_line('ae500000-0000-4000-8000-000000000010','business_bank',(now() at time zone 'Africa/Johannesburg')::date,'BANK-L2',-12345)::text,true);
do $$begin
 begin perform public.match_bank_line(current_setting('jc.l')::uuid,current_setting('jc.j')::uuid,'Own match');raise exception 'Self match accepted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae500000-0000-4000-8000-000000000002',true);
do $$begin
 begin perform public.match_bank_line(current_setting('jc.l')::uuid,current_setting('jc.j')::uuid,'Unposted match');raise exception 'Draft matched';exception when invalid_parameter_value then null;end;
end$$;
select public.review_business_journal(current_setting('jc.j')::uuid,'posted','Checked capital');
do $$begin
 begin perform public.match_bank_line(current_setting('jc.bad')::uuid,current_setting('jc.j')::uuid,'Incorrect direction');raise exception 'Wrong sign accepted';exception when invalid_parameter_value then null;end;
end$$;
select public.match_bank_line(current_setting('jc.l')::uuid,current_setting('jc.j')::uuid,'Checked statement line');
do $$begin
 if (select count(*) from public.practice_bank_line_matches)<>1 then raise exception 'Missing match';end if;
 begin perform public.match_bank_line(current_setting('jc.l')::uuid,current_setting('jc.j')::uuid,'Duplicate match');raise exception 'Duplicate allowed';exception when unique_violation then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae500000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_bank_lines) or exists(select 1 from public.practice_bank_line_matches) then raise exception 'Cross-tenant exposure';end if;
 begin perform public.match_bank_line(current_setting('jc.l')::uuid,current_setting('jc.j')::uuid,'Unrelated match');raise exception 'Cross tenant match';exception when insufficient_privilege then null;end;
end$$;
rollback;
