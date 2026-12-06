begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae700000-0000-4000-8000-000000000001','payroll-maker@example.invalid',now(),'{}'),
('ae700000-0000-4000-8000-000000000002','payroll-reviewer@example.invalid',now(),'{}'),
('ae700000-0000-4000-8000-000000000003','payroll-staff@example.invalid',now(),'{}'),
('ae700000-0000-4000-8000-000000000004','payroll-outsider@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('ae700000-0000-4000-8000-000000000010','Fictional Payroll Firm','ae700000-0000-4000-8000-000000000001','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ae700000-0000-4000-8000-000000000010','ae700000-0000-4000-8000-000000000001','owner','active'),
('ae700000-0000-4000-8000-000000000010','ae700000-0000-4000-8000-000000000002','administrator','active'),
('ae700000-0000-4000-8000-000000000010','ae700000-0000-4000-8000-000000000003','staff','active')
on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
set local role authenticated;
select set_config('request.jwt.claim.sub','ae700000-0000-4000-8000-000000000001',true);
select set_config('jc.payday',((now() at time zone 'Africa/Johannesburg')::date)::text,true);
insert into public.practice_employees(firm_id,user_id,employee_number,full_name,position_title,employment_type,started_on) values
('ae700000-0000-4000-8000-000000000010','ae700000-0000-4000-8000-000000000003','TEST-EMP','Fictional employee','Assistant','permanent','2020-01-01'),
('ae700000-0000-4000-8000-000000000010','ae700000-0000-4000-8000-000000000002','TEST-MGR','Fictional manager','Administrator','permanent','2020-01-01');
insert into public.practice_payroll_drafts(firm_id,employee_id,period_start,gross_minor,paye_minor,uif_minor,other_minor)
select firm_id,id,date_trunc('month',current_setting('jc.payday')::date)::date,100000,10000,1000,2000 from public.practice_employees;
select set_config('jc.payroll',(select d.id::text from public.practice_payroll_drafts d join public.practice_employees e on e.id=d.employee_id where e.employee_number='TEST-EMP'),true);
select set_config('jc.own',(select d.id::text from public.practice_payroll_drafts d join public.practice_employees e on e.id=d.employee_id where e.employee_number='TEST-MGR'),true);
do $$begin
 begin perform public.review_payroll_draft(current_setting('jc.payroll')::uuid,'approved','Self review');raise exception 'Self review accepted';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae700000-0000-4000-8000-000000000002',true);
do $$begin
 begin perform public.review_payroll_draft(current_setting('jc.own')::uuid,'approved','Own salary');raise exception 'Own salary approved';exception when insufficient_privilege then null;end;
 begin perform public.issue_payroll_payslip(current_setting('jc.payroll')::uuid,current_setting('jc.payday')::date,'BANK-1',87000,'Fictional address','Reviewed deduction',true);raise exception 'Unapproved issuance accepted';exception when invalid_parameter_value then null;end;
end$$;
select public.review_payroll_draft(current_setting('jc.payroll')::uuid,'approved','Verified fictional deductions');
do $$begin
 begin perform public.issue_payroll_payslip(current_setting('jc.payroll')::uuid,current_setting('jc.payday')::date,'BANK-1',86999,'Fictional address','Reviewed deduction',true);raise exception 'Mismatched payment accepted';exception when invalid_parameter_value then null;end;
end$$;
select public.issue_payroll_payslip(current_setting('jc.payroll')::uuid,current_setting('jc.payday')::date,'BANK-1',87000,'Fictional address','Reviewed deduction',true);
do $$begin
 begin perform public.issue_payroll_payslip(current_setting('jc.payroll')::uuid,current_setting('jc.payday')::date,'BANK-2',87000,'Fictional address','Reviewed deduction',true);raise exception 'Duplicate payslip accepted';exception when unique_violation then null;end;
 if not exists(select 1 from public.practice_issued_payslips where net_minor=87000 and employee_number='TEST-EMP') then raise exception 'Payslip missing';end if;
end$$;
select set_config('request.jwt.claim.sub','ae700000-0000-4000-8000-000000000003',true);
do $$begin
 if (select count(*) from public.practice_issued_payslips)<>1 then raise exception 'Employee cannot read own payslip';end if;
 if exists(select 1 from public.practice_payroll_drafts) or exists(select 1 from public.practice_payroll_reviews) then raise exception 'Draft or review exposed';end if;
 begin update public.practice_issued_payslips set net_minor=1;raise exception 'Employee edited payslip';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae700000-0000-4000-8000-000000000004',true);
do $$begin
 if exists(select 1 from public.practice_issued_payslips) then raise exception 'Cross-tenant payslip disclosure';end if;
end$$;
rollback;
