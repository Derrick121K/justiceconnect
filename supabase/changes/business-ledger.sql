-- Internal business ledger foundation. No trust money or bank transfers.
begin;
create table public.practice_business_journals (
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 effective_on date not null,
 reference text not null check(length(btrim(reference)) between 2 and 100),
 description text not null check(length(btrim(description)) between 5 and 500),
 debit_account text not null check(debit_account in ('business_bank','accounts_receivable','equipment','accounts_payable','capital','fee_income','other_income','operating_expense','payroll_expense')),
 credit_account text not null check(credit_account in ('business_bank','accounts_receivable','equipment','accounts_payable','capital','fee_income','other_income','operating_expense','payroll_expense')),
 amount_minor bigint not null check(amount_minor between 1 and 999999999999),
 created_by uuid not null references public.profiles(id) on delete restrict,
 created_at timestamptz not null default now(),
 check(debit_account<>credit_account),
 unique(firm_id,reference)
);
create index business_journals_firm_date_idx on public.practice_business_journals(firm_id,effective_on,id);
create table public.practice_business_journal_reviews (
 id uuid primary key default gen_random_uuid(),
 journal_id uuid not null unique references public.practice_business_journals(id) on delete restrict,
 decision text not null check(decision in ('posted','rejected')),
 note text not null check(length(btrim(note)) between 5 and 500),
 reviewer_id uuid not null references public.profiles(id) on delete restrict,
 created_at timestamptz not null default now()
);
alter table public.practice_business_journals enable row level security;
alter table public.practice_business_journal_reviews enable row level security;
revoke all on public.practice_business_journals,public.practice_business_journal_reviews from public,anon,authenticated;
grant select on public.practice_business_journals,public.practice_business_journal_reviews to authenticated;
create policy business_journal_read on public.practice_business_journals for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy business_review_read on public.practice_business_journal_reviews for select to authenticated using(exists(select 1 from public.practice_business_journals j where j.id=journal_id and private.can_manage_firm_people(j.firm_id)));
create function private.propose_business_journal(target_firm uuid,entry_date date,entry_ref text,entry_description text,debit_code text,credit_code text,entry_minor bigint)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); new_id uuid;
begin
 if actor is null or not private.can_manage_firm_people(target_firm) then raise exception 'Business accounting access denied' using errcode='42501';end if;
 if entry_date is null or entry_date>(now() at time zone 'Africa/Johannesburg')::date then raise exception 'Invalid posting date' using errcode='22023';end if;
 insert into public.practice_business_journals(firm_id,effective_on,reference,description,debit_account,credit_account,amount_minor,created_by)
 values(target_firm,entry_date,btrim(entry_ref),btrim(entry_description),debit_code,credit_code,entry_minor,actor) returning id into new_id;
 return new_id;
end;$$;
create function private.review_business_journal(target_journal uuid,review_decision text,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); j public.practice_business_journals%rowtype; new_id uuid;
begin
 if actor is null then raise exception 'Accounting review denied' using errcode='42501';end if;
 select * into j from public.practice_business_journals where id=target_journal for update;
 if not found or not private.can_manage_firm_people(j.firm_id) or j.created_by=actor then raise exception 'Accounting review denied' using errcode='42501';end if;
 if exists(select 1 from public.practice_business_journal_reviews where journal_id=j.id) then raise exception 'Journal already reviewed' using errcode='22023';end if;
 insert into public.practice_business_journal_reviews(journal_id,decision,note,reviewer_id) values(j.id,review_decision,btrim(review_note),actor) returning id into new_id;
 return new_id;
end;$$;
create function public.propose_business_journal(target_firm uuid,entry_date date,entry_ref text,entry_description text,debit_code text,credit_code text,entry_minor bigint)
returns uuid language sql security invoker set search_path='' as $$select private.propose_business_journal(target_firm,entry_date,entry_ref,entry_description,debit_code,credit_code,entry_minor)$$;
create function public.review_business_journal(target_journal uuid,review_decision text,review_note text)
returns uuid language sql security invoker set search_path='' as $$select private.review_business_journal(target_journal,review_decision,review_note)$$;
revoke all on function private.propose_business_journal(uuid,date,text,text,text,text,bigint),private.review_business_journal(uuid,text,text),public.propose_business_journal(uuid,date,text,text,text,text,bigint),public.review_business_journal(uuid,text,text) from public,anon,authenticated;
grant execute on function private.propose_business_journal(uuid,date,text,text,text,text,bigint),private.review_business_journal(uuid,text,text),public.propose_business_journal(uuid,date,text,text,text,text,bigint),public.review_business_journal(uuid,text,text) to authenticated;
-- RLS continues to apply inside the invoker function. Draft/rejected entries never affect totals.
create function public.business_trial_balance(target_firm uuid,as_of date)
returns table(account_code text,debit_minor numeric,credit_minor numeric,balance_minor numeric)
language sql stable security invoker set search_path='' as $$
 with posted as (select j.* from public.practice_business_journals j join public.practice_business_journal_reviews r on r.journal_id=j.id and r.decision='posted' where j.firm_id=target_firm and j.effective_on<=as_of),
 movements as (select debit_account as code,amount_minor::numeric as debit,0::numeric as credit from posted union all select credit_account,0::numeric,amount_minor::numeric from posted)
 select code,sum(debit),sum(credit),sum(debit)-sum(credit) from movements group by code order by code
$$;
revoke all on function public.business_trial_balance(uuid,date) from public,anon,authenticated;
grant execute on function public.business_trial_balance(uuid,date) to authenticated;
create trigger business_journal_audit after insert on public.practice_business_journals for each row execute function private.audit_practice_change();
create trigger business_review_audit after insert on public.practice_business_journal_reviews for each row execute function private.audit_practice_change();
commit;
