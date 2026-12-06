begin;
-- Fictional evidence register. No automatic remittance, interest payment or principal posting.
create table public.practice_trust_interest(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 investment_entry_id uuid references public.practice_trust_entries(id) on delete restrict,
 section_code text not null check(section_code in ('86_2','86_3','86_4')),
 statement_on date not null,
 reference text not null check(length(btrim(reference)) between 2 and 160),
 gross_minor bigint not null check(gross_minor between 1 and 999999999999),
 fund_minor bigint generated always as(case when section_code='86_4' then (gross_minor*5+50)/100 else gross_minor end) stored,
 beneficiary_minor bigint generated always as(case when section_code='86_4' then gross_minor-(gross_minor*5+50)/100 else 0 end) stored,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique(firm_id,section_code,reference),
 check((section_code='86_4')=(investment_entry_id is not null))
);
create table public.practice_trust_interest_reviews(
 id uuid primary key default gen_random_uuid(),
 interest_id uuid not null unique references public.practice_trust_interest(id) on delete restrict,
 decision text not null check(decision in ('verified','rejected')),
 evidence_reference text not null check(length(btrim(evidence_reference)) between 5 and 500),
 reviewer_id uuid not null references public.profiles(id),
 created_at timestamptz not null default now()
);
alter table public.practice_trust_interest enable row level security;
alter table public.practice_trust_interest_reviews enable row level security;
revoke all on public.practice_trust_interest,public.practice_trust_interest_reviews from public,anon,authenticated;
grant select on public.practice_trust_interest,public.practice_trust_interest_reviews to authenticated;
create policy interest_read on public.practice_trust_interest for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy interest_review_read on public.practice_trust_interest_reviews for select to authenticated using(exists(select 1 from public.practice_trust_interest i where i.id=interest_id and private.can_manage_firm_people(i.firm_id)));
create function private.record_trust_interest(target_firm uuid,section_name text,target_investment uuid,interest_date date,bank_reference text,gross_cents bigint)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); new_id uuid;
begin
 if actor is null or not private.trust_pilot_is_enabled() or not private.can_manage_firm_people(target_firm) then raise exception 'Trust pilot denied' using errcode='42501';end if;
 if interest_date is null or interest_date>(now() at time zone 'Africa/Johannesburg')::date then raise exception 'Invalid statement date' using errcode='22023';end if;
 if section_name='86_4' and not exists(select 1 from public.practice_trust_entries e join public.practice_trust_reviews r on r.entry_id=e.id and r.decision='posted' where e.id=target_investment and e.firm_id=target_firm and e.kind='investment_86_4' and e.evidence_on<=interest_date) then raise exception 'Posted investment required' using errcode='22023';end if;
 insert into public.practice_trust_interest(firm_id,investment_entry_id,section_code,statement_on,reference,gross_minor,created_by) values(target_firm,target_investment,section_name,interest_date,btrim(bank_reference),gross_cents,actor) returning id into new_id;
 return new_id;
end;$$;
create function private.review_trust_interest(target_interest uuid,review_decision text,evidence_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); i public.practice_trust_interest%rowtype; new_id uuid;
begin
 select * into i from public.practice_trust_interest where id=target_interest;
 if not found or actor is null or not private.trust_pilot_is_enabled() or not private.can_manage_firm_people(i.firm_id) or actor=i.created_by then raise exception 'Independent interest review denied' using errcode='42501';end if;
 insert into public.practice_trust_interest_reviews(interest_id,decision,evidence_reference,reviewer_id) values(i.id,review_decision,btrim(evidence_note),actor) returning id into new_id;
 return new_id;
end;$$;
create function public.record_trust_interest(target_firm uuid,section_name text,target_investment uuid,interest_date date,bank_reference text,gross_cents bigint)
returns uuid language sql security invoker set search_path='' as $$select private.record_trust_interest(target_firm,section_name,target_investment,interest_date,bank_reference,gross_cents)$$;
create function public.review_trust_interest(target_interest uuid,review_decision text,evidence_note text)
returns uuid language sql security invoker set search_path='' as $$select private.review_trust_interest(target_interest,review_decision,evidence_note)$$;
revoke all on function private.record_trust_interest(uuid,text,uuid,date,text,bigint),private.review_trust_interest(uuid,text,text),public.record_trust_interest(uuid,text,uuid,date,text,bigint),public.review_trust_interest(uuid,text,text) from public,anon,authenticated;
grant execute on function private.record_trust_interest(uuid,text,uuid,date,text,bigint),private.review_trust_interest(uuid,text,text),public.record_trust_interest(uuid,text,uuid,date,text,bigint),public.review_trust_interest(uuid,text,text) to authenticated;
create trigger trust_interest_audit after insert on public.practice_trust_interest for each row execute function private.audit_practice_change();
create trigger trust_interest_review_audit after insert on public.practice_trust_interest_reviews for each row execute function private.audit_practice_change();
-- Capture actual externally reported principal-only balances against independently derived creditor principal.
create table public.practice_trust_coverage_checks(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 checked_on date not null,
 evidence_reference text not null check(length(btrim(evidence_reference)) between 5 and 500),
 bank_minor bigint not null check(bank_minor between 0 and 999999999999),
 investment_minor bigint not null check(investment_minor between 0 and 999999999999),
 creditor_minor numeric not null check(creditor_minor>=0),
 difference_minor numeric generated always as(bank_minor+investment_minor-creditor_minor) stored,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique(firm_id,evidence_reference)
);
alter table public.practice_trust_coverage_checks enable row level security;
revoke all on public.practice_trust_coverage_checks from public,anon,authenticated;
grant select on public.practice_trust_coverage_checks to authenticated;
create policy trust_coverage_read on public.practice_trust_coverage_checks for select to authenticated using(private.can_manage_firm_people(firm_id));
create function private.record_trust_coverage(target_firm uuid,check_date date,evidence_note text,bank_cents bigint,investment_cents bigint)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); liability numeric; new_id uuid;
begin
 if actor is null or not private.trust_pilot_is_enabled() or not private.can_manage_firm_people(target_firm) then raise exception 'Trust coverage denied' using errcode='42501';end if;
 if check_date is null or check_date>(now() at time zone 'Africa/Johannesburg')::date then raise exception 'Invalid coverage date' using errcode='22023';end if;
 perform 1 from public.law_firms where id=target_firm for update;
 select coalesce(sum(liability_minor),0) into liability from public.trust_principal_balances(target_firm,check_date);
 insert into public.practice_trust_coverage_checks(firm_id,checked_on,evidence_reference,bank_minor,investment_minor,creditor_minor,created_by) values(target_firm,check_date,btrim(evidence_note),bank_cents,investment_cents,liability,actor) returning id into new_id;
 return new_id;
end;$$;
create function public.record_trust_coverage(target_firm uuid,check_date date,evidence_note text,bank_cents bigint,investment_cents bigint)
returns uuid language sql security invoker set search_path='' as $$select private.record_trust_coverage(target_firm,check_date,evidence_note,bank_cents,investment_cents)$$;
revoke all on function private.record_trust_coverage(uuid,date,text,bigint,bigint),public.record_trust_coverage(uuid,date,text,bigint,bigint) from public,anon,authenticated;
grant execute on function private.record_trust_coverage(uuid,date,text,bigint,bigint),public.record_trust_coverage(uuid,date,text,bigint,bigint) to authenticated;
create trigger trust_coverage_audit after insert on public.practice_trust_coverage_checks for each row execute function private.audit_practice_change();
commit;
