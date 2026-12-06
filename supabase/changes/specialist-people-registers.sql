-- Candidate additive change. Run in isolated acceptance database before hosted migration.
begin;
create table public.practice_specialist_records (
 id uuid primary key default gen_random_uuid(),
 matter_id uuid not null references public.practice_matters(id) on delete restrict,
 kind text not null check(kind in ('court_case','pleading','evidence','court_order','debtor','demand','repayment','collection','transfer','clearance','lodgement','registration','estate_asset','estate_liability','beneficiary','distribution','will_review','rental_property','lease','inspection','maintenance','rental_charge','scheme_unit','levy','scheme_resolution','scheme_notice','contract','employment','family','criminal','immigration','conflict')),
 title text not null check(length(btrim(title)) between 2 and 200),
 external_reference text check(length(external_reference)<=160),
 party_name text check(length(party_name)<=200),
 event_on date, due_on date,
 amount_minor bigint check(amount_minor between 0 and 999999999999),
 details text not null default '' check(length(details)<=10000),
 status text not null default 'open' check(status in ('open','in_progress','awaiting_review','completed','cancelled')),
 created_by uuid not null references public.profiles(id) default auth.uid(),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index practice_specialist_records_matter_idx on public.practice_specialist_records(matter_id,kind,status);
alter table public.practice_specialist_records enable row level security;
revoke all on public.practice_specialist_records from public,anon,authenticated;
grant select,insert(matter_id,kind,title,external_reference,party_name,event_on,due_on,amount_minor,details),update(title,external_reference,party_name,event_on,due_on,amount_minor,details,status) on public.practice_specialist_records to authenticated;
create policy specialist_read on public.practice_specialist_records for select to authenticated using(private.can_access_practice_matter(matter_id));
create policy specialist_insert on public.practice_specialist_records for insert to authenticated with check(created_by=(select auth.uid()) and private.can_edit_practice_matter(matter_id));
create policy specialist_update on public.practice_specialist_records for update to authenticated using(private.can_edit_practice_matter(matter_id)) with check(private.can_edit_practice_matter(matter_id));
create trigger specialist_updated before update on public.practice_specialist_records for each row execute function public.set_updated_at();
create trigger specialist_audit after insert or update on public.practice_specialist_records for each row execute function private.audit_practice_change();

create function private.can_manage_firm_people(target_firm uuid) returns boolean language sql stable security definer set search_path = '' as $$
 select auth.uid() is not null and exists(select 1 from public.profiles p join public.firm_members fm on fm.user_id=p.id join public.law_firms f on f.id=fm.firm_id
 where p.id=auth.uid() and p.status='active' and fm.firm_id=target_firm and fm.status='active' and fm.firm_role in ('owner','administrator') and f.status='active' and f.verification_status='verified')
$$;
revoke all on function private.can_manage_firm_people(uuid) from public,anon;
grant execute on function private.can_manage_firm_people(uuid) to authenticated;

-- Only HR managers may validate the active account of a prospective employee.
create function private.can_link_firm_employee(target_firm uuid,target_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
 select private.can_manage_firm_people(target_firm) and (target_user is null or exists(
 select 1 from public.firm_members fm join public.profiles p on p.id=fm.user_id
 where fm.firm_id=target_firm and fm.user_id=target_user and fm.status='active' and p.status='active'))
$$;
revoke all on function private.can_link_firm_employee(uuid,uuid) from public,anon;
grant execute on function private.can_link_firm_employee(uuid,uuid) to authenticated;

create table public.practice_employees(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 user_id uuid,
 employee_number text not null check(length(btrim(employee_number)) between 2 and 40),
 full_name text not null check(length(btrim(full_name)) between 2 and 160),
 position_title text not null check(length(btrim(position_title)) between 2 and 120),
 employment_type text not null check(employment_type in ('permanent','fixed_term','part_time','contractor')),
 started_on date not null,
 status text not null default 'active' check(status in ('active','inactive')),
 created_by uuid not null references public.profiles(id) default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 unique(firm_id,employee_number),unique(firm_id,user_id),unique(firm_id,id),
 foreign key(firm_id,user_id) references public.firm_members(firm_id,user_id) on delete restrict
);
create function private.is_linked_active_employee(target_firm uuid,target_employee uuid) returns boolean language sql stable security definer set search_path = '' as $$
 select auth.uid() is not null and exists(select 1 from public.practice_employees e
 join public.profiles p on p.id=e.user_id join public.firm_members fm on fm.firm_id=e.firm_id and fm.user_id=e.user_id join public.law_firms f on f.id=e.firm_id
 where e.id=target_employee and e.firm_id=target_firm and e.user_id=auth.uid() and e.status='active' and p.status='active' and fm.status='active' and f.status='active' and f.verification_status='verified')
$$;
revoke all on function private.is_linked_active_employee(uuid,uuid) from public,anon;
grant execute on function private.is_linked_active_employee(uuid,uuid) to authenticated;
alter table public.practice_employees enable row level security;
revoke all on public.practice_employees from public,anon,authenticated;
grant select,insert(firm_id,user_id,employee_number,full_name,position_title,employment_type,started_on),update(full_name,position_title,employment_type,started_on,status) on public.practice_employees to authenticated;
create policy employees_read on public.practice_employees for select to authenticated using(private.can_manage_firm_people(firm_id) or private.is_linked_active_employee(firm_id,id));
create policy employees_insert on public.practice_employees for insert to authenticated with check(created_by=(select auth.uid()) and private.can_link_firm_employee(firm_id,user_id));
create policy employees_update on public.practice_employees for update to authenticated using(private.can_manage_firm_people(firm_id)) with check(private.can_manage_firm_people(firm_id));
create trigger employees_updated before update on public.practice_employees for each row execute function public.set_updated_at();
create trigger employees_audit after insert or update on public.practice_employees for each row execute function private.audit_practice_change();

create table public.practice_attendance(
 id uuid primary key default gen_random_uuid(),firm_id uuid not null,employee_id uuid not null,
 work_on date not null,minutes integer not null check(minutes between 1 and 1440),
 description text not null default '' check(length(description)<=1000),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_by uuid not null references public.profiles(id) default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(firm_id,employee_id) references public.practice_employees(firm_id,id) on delete restrict,
 unique(firm_id,employee_id,work_on)
);
create table public.practice_leave_requests(
 id uuid primary key default gen_random_uuid(),firm_id uuid not null,employee_id uuid not null,
 leave_type text not null check(leave_type in ('annual','sick','family_responsibility','unpaid','other')),
 starts_on date not null,ends_on date not null check(ends_on>=starts_on),
 description text not null default '' check(length(description)<=1000),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_by uuid not null references public.profiles(id) default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(firm_id,employee_id) references public.practice_employees(firm_id,id) on delete restrict
);
alter table public.practice_attendance enable row level security;
alter table public.practice_leave_requests enable row level security;
revoke all on public.practice_attendance,public.practice_leave_requests from public,anon,authenticated;
grant select,insert(firm_id,employee_id,work_on,minutes,description),update(status) on public.practice_attendance to authenticated;
grant select,insert(firm_id,employee_id,leave_type,starts_on,ends_on,description),update(status) on public.practice_leave_requests to authenticated;
create policy attendance_read on public.practice_attendance for select to authenticated using(private.can_manage_firm_people(firm_id) or private.is_linked_active_employee(firm_id,employee_id));
create policy attendance_insert on public.practice_attendance for insert to authenticated with check(created_by=(select auth.uid()) and (private.can_manage_firm_people(firm_id) or private.is_linked_active_employee(firm_id,employee_id)));
create policy attendance_review on public.practice_attendance for update to authenticated using(private.can_manage_firm_people(firm_id) and status='pending' and created_by<>(select auth.uid())) with check(private.can_manage_firm_people(firm_id) and status in ('approved','rejected'));
create policy leave_read on public.practice_leave_requests for select to authenticated using(private.can_manage_firm_people(firm_id) or private.is_linked_active_employee(firm_id,employee_id));
create policy leave_insert on public.practice_leave_requests for insert to authenticated with check(created_by=(select auth.uid()) and (private.can_manage_firm_people(firm_id) or private.is_linked_active_employee(firm_id,employee_id)));
create policy leave_review on public.practice_leave_requests for update to authenticated using(private.can_manage_firm_people(firm_id) and status='pending' and created_by<>(select auth.uid())) with check(private.can_manage_firm_people(firm_id) and status in ('approved','rejected'));
create trigger attendance_updated before update on public.practice_attendance for each row execute function public.set_updated_at();
create trigger leave_updated before update on public.practice_leave_requests for each row execute function public.set_updated_at();
create trigger attendance_audit after insert or update on public.practice_attendance for each row execute function private.audit_practice_change();
create trigger leave_audit after insert or update on public.practice_leave_requests for each row execute function private.audit_practice_change();

create table public.practice_payroll_drafts(
 id uuid primary key default gen_random_uuid(),firm_id uuid not null,employee_id uuid not null,
 period_start date not null check(extract(day from period_start)=1),
 gross_minor bigint not null check(gross_minor between 0 and 999999999),
 paye_minor bigint not null check(paye_minor between 0 and 999999999),
 uif_minor bigint not null check(uif_minor between 0 and 999999999),
 other_minor bigint not null check(other_minor between 0 and 999999999),
 net_minor bigint generated always as(gross_minor-paye_minor-uif_minor-other_minor) stored,
 notes text not null default '' check(length(notes)<=1000),
 created_by uuid not null references public.profiles(id) default auth.uid(),created_at timestamptz not null default now(),
 foreign key(firm_id,employee_id) references public.practice_employees(firm_id,id) on delete restrict,
 check(gross_minor>=paye_minor+uif_minor+other_minor),unique(firm_id,employee_id,period_start)
);
alter table public.practice_payroll_drafts enable row level security;
revoke all on public.practice_payroll_drafts from public,anon,authenticated;
grant select,insert(firm_id,employee_id,period_start,gross_minor,paye_minor,uif_minor,other_minor,notes) on public.practice_payroll_drafts to authenticated;
create policy payroll_draft_read on public.practice_payroll_drafts for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy payroll_draft_insert on public.practice_payroll_drafts for insert to authenticated with check(created_by=(select auth.uid()) and private.can_manage_firm_people(firm_id));
create trigger payroll_draft_audit after insert on public.practice_payroll_drafts for each row execute function private.audit_practice_change();
commit;
