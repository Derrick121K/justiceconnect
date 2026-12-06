begin;
-- Controlled regular-salary payroll: independently reviewed amounts, externally recorded payment.
-- No bank execution or SARS submission; restricted to fixed monthly salary without hours-based components.
create table public.practice_payroll_reviews(
 id uuid primary key default gen_random_uuid(),
 draft_id uuid not null unique references public.practice_payroll_drafts(id) on delete restrict,
 reviewer_id uuid not null references public.profiles(id),
 decision text not null check(decision in ('approved','rejected')),
 note text not null check(length(btrim(note)) between 5 and 500),
 created_at timestamptz not null default now()
);
create table public.practice_issued_payslips(
 id uuid primary key default gen_random_uuid(),
 draft_id uuid not null unique references public.practice_payroll_drafts(id) on delete restrict,
 firm_id uuid not null,
 employee_id uuid not null,
 employer_name text not null,
 employer_address text not null check(length(btrim(employer_address)) between 5 and 500),
 employee_name text not null,
 employee_number text not null,
 occupation text not null,
 period_start date not null,
 gross_minor bigint not null,
 paye_minor bigint not null,
 uif_minor bigint not null,
 other_minor bigint not null,
 other_description text not null check(length(other_description)<=500),
 net_minor bigint not null check(net_minor=gross_minor-paye_minor-uif_minor-other_minor),
 paid_on date not null,
 payment_reference text not null check(length(btrim(payment_reference)) between 2 and 160),
 issued_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 foreign key(firm_id,employee_id) references public.practice_employees(firm_id,id) on delete restrict,
 unique(firm_id,payment_reference),
 check(other_minor=0 or length(btrim(other_description))>=2)
);
alter table public.practice_payroll_reviews enable row level security;
alter table public.practice_issued_payslips enable row level security;
revoke all on public.practice_payroll_reviews,public.practice_issued_payslips from public,anon,authenticated;
grant select on public.practice_payroll_reviews,public.practice_issued_payslips to authenticated;
create policy payroll_review_read on public.practice_payroll_reviews for select to authenticated using(exists(select 1 from public.practice_payroll_drafts d where d.id=draft_id and private.can_manage_firm_people(d.firm_id)));
create policy issued_payslip_read on public.practice_issued_payslips for select to authenticated using(private.can_manage_firm_people(firm_id) or private.is_linked_active_employee(firm_id,employee_id));
create function private.review_payroll_draft(target_draft uuid,review_decision text,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare d public.practice_payroll_drafts%rowtype; e public.practice_employees%rowtype; actor uuid:=auth.uid(); new_id uuid;
begin
 select * into d from public.practice_payroll_drafts where id=target_draft for update;
 if not found or actor is null or not private.can_manage_firm_people(d.firm_id) or actor=d.created_by then raise exception 'Independent payroll review denied' using errcode='42501';end if;
 select * into e from public.practice_employees where id=d.employee_id and firm_id=d.firm_id;
 if not found or e.user_id=actor then raise exception 'Own payroll review denied' using errcode='42501';end if;
 if review_decision='approved' and (e.status<>'active' or e.employment_type='contractor' or d.period_start> (now() at time zone 'Africa/Johannesburg')::date or e.started_on >= (d.period_start+interval '1 month')::date) then raise exception 'Unsupported payroll draft' using errcode='22023';end if;
 insert into public.practice_payroll_reviews(draft_id,reviewer_id,decision,note) values(d.id,actor,review_decision,btrim(review_note)) returning id into new_id;
 return new_id;
end;$$;
create function private.issue_payroll_payslip(target_draft uuid,paid_date date,payment_ref text,actual_cents bigint,employer_location text,deduction_details text,regular_salary_confirmed boolean)
returns uuid language plpgsql security definer set search_path='' as $$
declare d public.practice_payroll_drafts%rowtype; e public.practice_employees%rowtype; actor uuid:=auth.uid(); new_id uuid; employer text;
begin
 select * into d from public.practice_payroll_drafts where id=target_draft for update;
 if not found or actor is null or not private.can_manage_firm_people(d.firm_id) or actor=d.created_by then raise exception 'Payslip issuance denied' using errcode='42501';end if;
 select * into e from public.practice_employees where id=d.employee_id and firm_id=d.firm_id;
 if not found or e.user_id=actor or e.status<>'active' or e.employment_type='contractor' then raise exception 'Payslip issuance denied' using errcode='42501';end if;
 if not exists(select 1 from public.practice_payroll_reviews where draft_id=d.id and decision='approved') or regular_salary_confirmed is distinct from true or actual_cents is distinct from d.net_minor or paid_date is null or paid_date<d.period_start or paid_date>(now() at time zone 'Africa/Johannesburg')::date then raise exception 'Approved regular salary and matching external payment evidence required' using errcode='22023';end if;
 select legal_name into employer from public.law_firms where id=d.firm_id;
 insert into public.practice_issued_payslips(draft_id,firm_id,employee_id,employer_name,employer_address,employee_name,employee_number,occupation,period_start,gross_minor,paye_minor,uif_minor,other_minor,other_description,net_minor,paid_on,payment_reference,issued_by)
 values(d.id,d.firm_id,e.id,employer,btrim(employer_location),e.full_name,e.employee_number,e.position_title,d.period_start,d.gross_minor,d.paye_minor,d.uif_minor,d.other_minor,coalesce(btrim(deduction_details),''),d.net_minor,paid_date,btrim(payment_ref),actor) returning id into new_id;
 return new_id;
end;$$;
create function public.review_payroll_draft(target_draft uuid,review_decision text,review_note text) returns uuid language sql security invoker set search_path='' as $$select private.review_payroll_draft(target_draft,review_decision,review_note)$$;
create function public.issue_payroll_payslip(target_draft uuid,paid_date date,payment_ref text,actual_cents bigint,employer_location text,deduction_details text,regular_salary_confirmed boolean) returns uuid language sql security invoker set search_path='' as $$select private.issue_payroll_payslip(target_draft,paid_date,payment_ref,actual_cents,employer_location,deduction_details,regular_salary_confirmed)$$;
revoke all on function private.review_payroll_draft(uuid,text,text),private.issue_payroll_payslip(uuid,date,text,bigint,text,text,boolean),public.review_payroll_draft(uuid,text,text),public.issue_payroll_payslip(uuid,date,text,bigint,text,text,boolean) from public,anon,authenticated;
grant execute on function private.review_payroll_draft(uuid,text,text),private.issue_payroll_payslip(uuid,date,text,bigint,text,text,boolean),public.review_payroll_draft(uuid,text,text),public.issue_payroll_payslip(uuid,date,text,bigint,text,text,boolean) to authenticated;
create trigger payroll_review_audit after insert on public.practice_payroll_reviews for each row execute function private.audit_practice_change();
create trigger issued_payslip_audit after insert on public.practice_issued_payslips for each row execute function private.audit_practice_change();
commit;
