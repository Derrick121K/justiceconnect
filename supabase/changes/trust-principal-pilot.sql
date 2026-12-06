-- Fictional pilot only. No bank execution, statutory interest or production trust accounting.
begin;
create table private.trust_pilot_settings(singleton boolean primary key default true check(singleton), enabled boolean not null default false);
insert into private.trust_pilot_settings default values;
revoke all on private.trust_pilot_settings from public,anon,authenticated;
create function private.trust_pilot_is_enabled() returns boolean language sql stable security definer set search_path='' as $$select auth.uid() is not null and coalesce((select enabled from private.trust_pilot_settings where singleton),false)$$;
create function public.trust_pilot_enabled() returns boolean language sql stable security invoker set search_path='' as $$select private.trust_pilot_is_enabled()$$;
revoke all on function private.trust_pilot_is_enabled(),public.trust_pilot_enabled() from public,anon,authenticated;
grant execute on function private.trust_pilot_is_enabled(),public.trust_pilot_enabled() to authenticated;
create table public.practice_trust_entries(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 matter_id uuid not null references public.practice_matters(id) on delete restrict,
 kind text not null check(kind in ('receipt','disbursement','investment_86_4','redemption_86_4')),
 evidence_on date not null,
 reference text not null check(length(btrim(reference)) between 2 and 100),
 investment_reference text check(length(btrim(investment_reference)) between 2 and 100),
 instruction_reference text check(length(btrim(instruction_reference)) between 2 and 160),
 amount_minor bigint not null check(amount_minor between 1 and 999999999999),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique(firm_id,reference),
 check((kind in ('investment_86_4','redemption_86_4'))=(investment_reference is not null)),
 check((kind='investment_86_4')=(instruction_reference is not null))
);
create index trust_entries_matter_idx on public.practice_trust_entries(firm_id,matter_id);
create table public.practice_trust_reviews(
 id uuid primary key default gen_random_uuid(),
 entry_id uuid not null unique references public.practice_trust_entries(id) on delete restrict,
 decision text not null check(decision in ('posted','rejected')),
 reviewer_id uuid not null references public.profiles(id),
 note text not null check(length(btrim(note)) between 5 and 500),
 posted_on date not null default ((now() at time zone 'Africa/Johannesburg')::date),
 created_at timestamptz not null default now()
);
alter table public.practice_trust_entries enable row level security;
alter table public.practice_trust_reviews enable row level security;
revoke all on public.practice_trust_entries,public.practice_trust_reviews from public,anon,authenticated;
grant select on public.practice_trust_entries,public.practice_trust_reviews to authenticated;
create policy trust_entry_read on public.practice_trust_entries for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy trust_review_read on public.practice_trust_reviews for select to authenticated using(exists(select 1 from public.practice_trust_entries e where e.id=entry_id and private.can_manage_firm_people(e.firm_id)));
create function private.propose_trust_entry(target_matter uuid,entry_kind text,evidence_date date,bank_ref text,investment_ref text,instruction_ref text,entry_minor bigint)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); firm uuid; new_id uuid;
begin
 select firm_id into firm from public.practice_matters where id=target_matter;
 if not private.trust_pilot_is_enabled() or firm is null or not private.can_manage_firm_people(firm) then raise exception 'Fictional trust pilot unavailable' using errcode='42501';end if;
 if evidence_date is null or evidence_date>(now() at time zone 'Africa/Johannesburg')::date then raise exception 'Invalid evidence date' using errcode='22023';end if;
 insert into public.practice_trust_entries(firm_id,matter_id,kind,evidence_on,reference,investment_reference,instruction_reference,amount_minor,created_by)
 values(firm,target_matter,entry_kind,evidence_date,btrim(bank_ref),nullif(btrim(investment_ref),''),nullif(btrim(instruction_ref),''),entry_minor,actor) returning id into new_id;
 return new_id;
end;$$;
create function public.trust_principal_balances(target_firm uuid,as_of date)
returns table(matter_id uuid,bank_minor numeric,invested_minor numeric,liability_minor numeric)
language sql stable security invoker set search_path='' as $$
 select e.matter_id,
 sum(case e.kind when 'receipt' then e.amount_minor when 'disbursement' then -e.amount_minor when 'investment_86_4' then -e.amount_minor else e.amount_minor end),
 sum(case e.kind when 'investment_86_4' then e.amount_minor when 'redemption_86_4' then -e.amount_minor else 0 end),
 sum(case e.kind when 'receipt' then e.amount_minor when 'disbursement' then -e.amount_minor else 0 end)
 from public.practice_trust_entries e join public.practice_trust_reviews r on r.entry_id=e.id and r.decision='posted'
 where e.firm_id=target_firm and r.posted_on<=as_of group by e.matter_id
$$;
create function private.review_trust_entry(target_entry uuid,review_decision text,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); e public.practice_trust_entries%rowtype; cash numeric; invested numeric; new_id uuid;
begin
 select * into e from public.practice_trust_entries where id=target_entry;
 if not found or not private.trust_pilot_is_enabled() or actor=e.created_by or not private.can_manage_firm_people(e.firm_id) then raise exception 'Trust review denied' using errcode='42501';end if;
 -- Serialize all approvals for a firm, including concurrent withdrawals and redemptions.
 perform 1 from public.law_firms where id=e.firm_id for update;
 if exists(select 1 from public.practice_trust_reviews where entry_id=e.id) or review_decision is null or review_decision not in ('posted','rejected') then raise exception 'Already reviewed or invalid decision' using errcode='22023';end if;
 if review_decision='posted' then
   select coalesce(sum(case x.kind when 'receipt' then x.amount_minor when 'disbursement' then -x.amount_minor when 'investment_86_4' then -x.amount_minor else x.amount_minor end),0)
   into cash from public.practice_trust_entries x join public.practice_trust_reviews r on r.entry_id=x.id and r.decision='posted' where x.firm_id=e.firm_id and x.matter_id=e.matter_id;
   select coalesce(sum(case x.kind when 'investment_86_4' then x.amount_minor when 'redemption_86_4' then -x.amount_minor else 0 end),0)
   into invested from public.practice_trust_entries x join public.practice_trust_reviews r on r.entry_id=x.id and r.decision='posted' where x.firm_id=e.firm_id and x.matter_id=e.matter_id and x.investment_reference=e.investment_reference;
   if (e.kind in ('disbursement','investment_86_4') and e.amount_minor>cash) or (e.kind='redemption_86_4' and e.amount_minor>invested) then raise exception 'Insufficient matter principal' using errcode='22023';end if;
 end if;
 insert into public.practice_trust_reviews(entry_id,decision,reviewer_id,note) values(e.id,review_decision,actor,btrim(review_note)) returning id into new_id;
 return new_id;
end;$$;
create function public.propose_trust_entry(target_matter uuid,entry_kind text,evidence_date date,bank_ref text,investment_ref text,instruction_ref text,entry_minor bigint)
returns uuid language sql security invoker set search_path='' as $$select private.propose_trust_entry(target_matter,entry_kind,evidence_date,bank_ref,investment_ref,instruction_ref,entry_minor)$$;
create function public.review_trust_entry(target_entry uuid,review_decision text,review_note text)
returns uuid language sql security invoker set search_path='' as $$select private.review_trust_entry(target_entry,review_decision,review_note)$$;
revoke all on function private.propose_trust_entry(uuid,text,date,text,text,text,bigint),private.review_trust_entry(uuid,text,text),public.propose_trust_entry(uuid,text,date,text,text,text,bigint),public.review_trust_entry(uuid,text,text),public.trust_principal_balances(uuid,date) from public,anon,authenticated;
grant execute on function private.propose_trust_entry(uuid,text,date,text,text,text,bigint),private.review_trust_entry(uuid,text,text),public.propose_trust_entry(uuid,text,date,text,text,text,bigint),public.review_trust_entry(uuid,text,text),public.trust_principal_balances(uuid,date) to authenticated;
create trigger trust_entry_audit after insert on public.practice_trust_entries for each row execute function private.audit_practice_change();
create trigger trust_review_audit after insert on public.practice_trust_reviews for each row execute function private.audit_practice_change();

-- Immutable balance-comparison evidence, NOT a line-by-line statutory reconciliation.
create table public.practice_bank_comparisons(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 account_kind text not null check(account_kind in ('business_bank','trust_bank','trust_investment_principal')),
 statement_on date not null,
 statement_reference text not null check(length(btrim(statement_reference)) between 2 and 160),
 statement_minor bigint not null check(statement_minor between -999999999999 and 999999999999),
 book_minor numeric not null,
 difference_minor numeric generated always as(statement_minor-book_minor) stored,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique(firm_id,account_kind,statement_reference)
);
alter table public.practice_bank_comparisons enable row level security;
revoke all on public.practice_bank_comparisons from public,anon,authenticated;
grant select on public.practice_bank_comparisons to authenticated;
create policy bank_comparison_read on public.practice_bank_comparisons for select to authenticated using(private.can_manage_firm_people(firm_id));
create function private.record_bank_comparison(target_firm uuid,account_code text,statement_date date,statement_ref text,statement_cents bigint)
returns uuid language plpgsql security definer set search_path='' as $$
declare book numeric; new_id uuid; actor uuid:=auth.uid();
begin
 if actor is null or not private.can_manage_firm_people(target_firm) or (account_code<>'business_bank' and not private.trust_pilot_is_enabled()) then raise exception 'Comparison denied' using errcode='42501';end if;
 if statement_date is null or statement_date>(now() at time zone 'Africa/Johannesburg')::date or account_code is null or account_code not in ('business_bank','trust_bank','trust_investment_principal') then raise exception 'Invalid comparison' using errcode='22023';end if;
 if account_code='business_bank' then select coalesce(sum(balance_minor),0) into book from public.business_trial_balance(target_firm,statement_date) t where t.account_code='business_bank';
 else select coalesce(sum(case when account_code='trust_bank' then bank_minor else invested_minor end),0) into book from public.trust_principal_balances(target_firm,statement_date);end if;
 insert into public.practice_bank_comparisons(firm_id,account_kind,statement_on,statement_reference,statement_minor,book_minor,created_by) values(target_firm,account_code,statement_date,btrim(statement_ref),statement_cents,book,actor) returning id into new_id;
 return new_id;
end;$$;
create function public.record_bank_comparison(target_firm uuid,account_code text,statement_date date,statement_ref text,statement_cents bigint)
returns uuid language sql security invoker set search_path='' as $$select private.record_bank_comparison(target_firm,account_code,statement_date,statement_ref,statement_cents)$$;
revoke all on function private.record_bank_comparison(uuid,text,date,text,bigint),public.record_bank_comparison(uuid,text,date,text,bigint) from public,anon,authenticated;
grant execute on function private.record_bank_comparison(uuid,text,date,text,bigint),public.record_bank_comparison(uuid,text,date,text,bigint) to authenticated;
create trigger bank_comparison_audit after insert on public.practice_bank_comparisons for each row execute function private.audit_practice_change();
commit;

