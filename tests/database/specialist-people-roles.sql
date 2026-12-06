begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ad000000-0000-4000-8000-000000000001','manager@example.invalid',now(),'{}'),
('ad000000-0000-4000-8000-000000000002','staff@example.invalid',now(),'{}'),
('ad000000-0000-4000-8000-000000000003','outsider@example.invalid',now(),'{}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('ad000000-0000-4000-8000-000000000010','Fictional Firm A','ad000000-0000-4000-8000-000000000001','active','verified'),
('ad000000-0000-4000-8000-000000000011','Fictional Firm B','ad000000-0000-4000-8000-000000000003','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('ad000000-0000-4000-8000-000000000010','ad000000-0000-4000-8000-000000000001','owner','active'),
('ad000000-0000-4000-8000-000000000010','ad000000-0000-4000-8000-000000000002','staff','active'),
('ad000000-0000-4000-8000-000000000011','ad000000-0000-4000-8000-000000000003','owner','active')
on conflict(firm_id,user_id) do update set firm_role=excluded.firm_role,status=excluded.status;
insert into public.practice_matters(id,firm_id,title,client_name,responsible_user_id,created_by) values
('ad000000-0000-4000-8000-000000000020','ad000000-0000-4000-8000-000000000010','Fictional specialist matter','Test client','ad000000-0000-4000-8000-000000000001','ad000000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','ad000000-0000-4000-8000-000000000001',true);
insert into public.practice_specialist_records(matter_id,kind,title) values('ad000000-0000-4000-8000-000000000020','estate_asset','Test asset');
update public.practice_specialist_records set status='awaiting_review' where matter_id='ad000000-0000-4000-8000-000000000020';
insert into public.practice_employees(firm_id,user_id,employee_number,full_name,position_title,employment_type,started_on)
values('ad000000-0000-4000-8000-000000000010','ad000000-0000-4000-8000-000000000002','TEST01','Test Employee','Test position','permanent','2026-01-01');
do $$begin
 if private.can_link_firm_employee('ad000000-0000-4000-8000-000000000011','ad000000-0000-4000-8000-000000000003') then
   raise exception 'Manager could link employees in another firm';
 end if;
 begin
   insert into public.practice_employees(firm_id,user_id,employee_number,full_name,position_title,employment_type,started_on)
   values('ad000000-0000-4000-8000-000000000010','ad000000-0000-4000-8000-000000000003','TEST02','Unrelated user','Test position','permanent','2026-01-01');
   raise exception 'Manager linked a user who does not belong to their firm';
 exception when insufficient_privilege then null;
 end;
end$$;
insert into public.practice_payroll_drafts(firm_id,employee_id,period_start,gross_minor,paye_minor,uif_minor,other_minor)
select firm_id,id,'2026-12-01',100000,10000,1000,2000 from public.practice_employees where employee_number='TEST01';
do $$begin if not exists(select 1 from public.practice_payroll_drafts where net_minor=87000) then raise exception 'Payroll net mismatch';end if;end$$;
select set_config('request.jwt.claim.sub','ad000000-0000-4000-8000-000000000002',true);
do $$begin
 if not exists(select 1 from public.practice_employees where employee_number='TEST01') then raise exception 'Employee cannot read own record';end if;
 if exists(select 1 from public.practice_payroll_drafts) then raise exception 'Staff saw unissued payroll draft';end if;
 if exists(select 1 from public.practice_specialist_records) then raise exception 'Staff saw unrelated specialist matter';end if;
end$$;
insert into public.practice_leave_requests(firm_id,employee_id,leave_type,starts_on,ends_on) select firm_id,id,'annual','2026-12-07','2026-12-08' from public.practice_employees where employee_number='TEST01';
update public.practice_leave_requests set status='approved';
do $$begin if not exists(select 1 from public.practice_leave_requests where status='pending') then raise exception 'Staff self-approved leave';end if;end$$;
select set_config('request.jwt.claim.sub','ad000000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_employees) or exists(select 1 from public.practice_payroll_drafts) or exists(select 1 from public.practice_leave_requests) or exists(select 1 from public.practice_specialist_records) then raise exception 'Cross-tenant read';end if;
 begin insert into public.practice_specialist_records(matter_id,kind,title) values('ad000000-0000-4000-8000-000000000020','estate_asset','Unrelated record');raise exception 'Cross-tenant write';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ad000000-0000-4000-8000-000000000001',true);
update public.practice_leave_requests set status='approved' where status='pending';
do $$begin if not exists(select 1 from public.practice_leave_requests where status='approved') then raise exception 'Manager could not approve leave';end if;end$$;
rollback;
