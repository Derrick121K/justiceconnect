begin;
-- Manual bank statement line evidence and independently confirmed exact matches.
create table public.practice_bank_lines(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 account_kind text not null check(account_kind in ('business_bank','trust_bank')),
 bank_date date not null,
 bank_reference text not null check(length(btrim(bank_reference)) between 2 and 160),
 signed_minor bigint not null check(signed_minor between -999999999999 and 999999999999 and signed_minor<>0),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique(firm_id,account_kind,bank_reference)
);
create table public.practice_bank_line_matches(
 id uuid primary key default gen_random_uuid(),
 bank_line_id uuid not null unique references public.practice_bank_lines(id) on delete restrict,
 journal_id uuid unique references public.practice_business_journals(id) on delete restrict,
 trust_entry_id uuid unique references public.practice_trust_entries(id) on delete restrict,
 reviewer_id uuid not null references public.profiles(id),
 note text not null check(length(btrim(note)) between 5 and 500),
 created_at timestamptz not null default now(),
 check(num_nonnulls(journal_id,trust_entry_id)=1)
);
alter table public.practice_bank_lines enable row level security;
alter table public.practice_bank_line_matches enable row level security;
revoke all on public.practice_bank_lines,public.practice_bank_line_matches from public,anon,authenticated;
grant select on public.practice_bank_lines,public.practice_bank_line_matches to authenticated;
create policy bank_line_read on public.practice_bank_lines for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy bank_match_read on public.practice_bank_line_matches for select to authenticated using(exists(select 1 from public.practice_bank_lines l where l.id=bank_line_id and private.can_manage_firm_people(l.firm_id)));
create function private.record_bank_line(target_firm uuid,account_code text,line_date date,line_ref text,line_minor bigint)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); result uuid;
begin
 if actor is null or not private.can_manage_firm_people(target_firm) or (account_code='trust_bank' and not private.trust_pilot_is_enabled()) then raise exception 'Bank line denied' using errcode='42501';end if;
 if line_date is null or line_date>(now() at time zone 'Africa/Johannesburg')::date then raise exception 'Invalid bank date' using errcode='22023';end if;
 insert into public.practice_bank_lines(firm_id,account_kind,bank_date,bank_reference,signed_minor,created_by)
 values(target_firm,account_code,line_date,btrim(line_ref),line_minor,actor) returning id into result;
 return result;
end;$$;
create function private.match_bank_line(target_line uuid,target_entry uuid,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); l public.practice_bank_lines%rowtype; movement bigint; result uuid;
begin
 select * into l from public.practice_bank_lines where id=target_line for update;
 if not found or actor is null or actor=l.created_by or not private.can_manage_firm_people(l.firm_id) or (l.account_kind='trust_bank' and not private.trust_pilot_is_enabled()) then raise exception 'Independent bank match denied' using errcode='42501';end if;
 if l.account_kind='business_bank' then
  select case when j.debit_account='business_bank' then j.amount_minor when j.credit_account='business_bank' then -j.amount_minor end
  into movement from public.practice_business_journals j join public.practice_business_journal_reviews r on r.journal_id=j.id and r.decision='posted' where j.id=target_entry and j.firm_id=l.firm_id;
 else
  select case when e.kind in ('receipt','redemption_86_4') then e.amount_minor else -e.amount_minor end
  into movement from public.practice_trust_entries e join public.practice_trust_reviews r on r.entry_id=e.id and r.decision='posted' where e.id=target_entry and e.firm_id=l.firm_id;
 end if;
 if movement is distinct from l.signed_minor then raise exception 'No exact posted movement match' using errcode='22023';end if;
 insert into public.practice_bank_line_matches(bank_line_id,journal_id,trust_entry_id,reviewer_id,note) values(l.id,case when l.account_kind='business_bank' then target_entry end,case when l.account_kind='trust_bank' then target_entry end,actor,btrim(review_note)) returning id into result;
 return result;
end;$$;
create function public.record_bank_line(target_firm uuid,account_code text,line_date date,line_ref text,line_minor bigint) returns uuid language sql security invoker set search_path='' as $$select private.record_bank_line(target_firm,account_code,line_date,line_ref,line_minor)$$;
create function public.match_bank_line(target_line uuid,target_entry uuid,review_note text) returns uuid language sql security invoker set search_path='' as $$select private.match_bank_line(target_line,target_entry,review_note)$$;
revoke all on function private.record_bank_line(uuid,text,date,text,bigint),private.match_bank_line(uuid,uuid,text),public.record_bank_line(uuid,text,date,text,bigint),public.match_bank_line(uuid,uuid,text) from public,anon,authenticated;
grant execute on function private.record_bank_line(uuid,text,date,text,bigint),private.match_bank_line(uuid,uuid,text),public.record_bank_line(uuid,text,date,text,bigint),public.match_bank_line(uuid,uuid,text) to authenticated;
create trigger bank_line_audit after insert on public.practice_bank_lines for each row execute function private.audit_practice_change();
create trigger bank_match_audit after insert on public.practice_bank_line_matches for each row execute function private.audit_practice_change();
commit;
