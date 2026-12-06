begin;
-- Cumulative exact-match closure; not a statutory certificate.
create table public.practice_bank_period_closures(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 account_kind text not null check(account_kind in ('business_bank','trust_bank')),
 closed_through date not null,
 comparison_id uuid not null unique references public.practice_bank_comparisons(id) on delete restrict,
 closing_minor numeric not null,
 matched_count bigint not null check(matched_count>=0),
 closed_by uuid not null references public.profiles(id),
 note text not null check(length(btrim(note)) between 5 and 500),
 created_at timestamptz not null default now(),
 unique(firm_id,account_kind,closed_through)
);
alter table public.practice_bank_period_closures enable row level security;
revoke all on public.practice_bank_period_closures from public,anon,authenticated;
grant select on public.practice_bank_period_closures to authenticated;
create policy bank_close_read on public.practice_bank_period_closures for select to authenticated using(private.can_manage_firm_people(firm_id));
create function private.assert_open_bank_period(target_firm uuid,account_code text,movement_date date)
returns void language plpgsql security definer set search_path='' as $$
begin
 perform 1 from public.law_firms where id=target_firm for update;
 if exists(select 1 from public.practice_bank_period_closures c where c.firm_id=target_firm and c.account_kind=account_code and c.closed_through>=movement_date) then
 raise exception 'Closed bank period' using errcode='22023';end if;
end;$$;
revoke all on function private.assert_open_bank_period(uuid,text,date) from public,anon,authenticated;
create function private.guard_closed_bank_period() returns trigger language plpgsql security definer set search_path='' as $$
declare j public.practice_business_journals%rowtype; e public.practice_trust_entries%rowtype; l public.practice_bank_lines%rowtype;
begin
 case tg_table_name
 when 'practice_business_journals' then
  if new.debit_account='business_bank' or new.credit_account='business_bank' then perform private.assert_open_bank_period(new.firm_id,'business_bank',new.effective_on);end if;
 when 'practice_business_journal_reviews' then
  if new.decision='posted' then
   select * into j from public.practice_business_journals where id=new.journal_id;
   if j.debit_account='business_bank' or j.credit_account='business_bank' then perform private.assert_open_bank_period(j.firm_id,'business_bank',j.effective_on);end if;
  end if;
 when 'practice_trust_entries' then perform private.assert_open_bank_period(new.firm_id,'trust_bank',new.evidence_on);
 when 'practice_trust_reviews' then
  if new.decision='posted' then select * into e from public.practice_trust_entries where id=new.entry_id;perform private.assert_open_bank_period(e.firm_id,'trust_bank',least(e.evidence_on,new.posted_on));end if;
 when 'practice_bank_lines' then perform private.assert_open_bank_period(new.firm_id,new.account_kind,new.bank_date);
 when 'practice_bank_line_matches' then
  select * into l from public.practice_bank_lines where id=new.bank_line_id;
  perform private.assert_open_bank_period(l.firm_id,l.account_kind,l.bank_date);
  if new.journal_id is not null then select * into j from public.practice_business_journals where id=new.journal_id;perform private.assert_open_bank_period(j.firm_id,'business_bank',j.effective_on);
  else select * into e from public.practice_trust_entries where id=new.trust_entry_id;perform private.assert_open_bank_period(e.firm_id,'trust_bank',e.evidence_on);end if;
 end case;
 return new;
end;$$;
revoke all on function private.guard_closed_bank_period() from public,anon,authenticated;
create trigger guard_closed_business_journal before insert on public.practice_business_journals for each row execute function private.guard_closed_bank_period();
create trigger guard_closed_business_review before insert on public.practice_business_journal_reviews for each row execute function private.guard_closed_bank_period();
create trigger guard_closed_trust_entry before insert on public.practice_trust_entries for each row execute function private.guard_closed_bank_period();
create trigger guard_closed_trust_review before insert on public.practice_trust_reviews for each row execute function private.guard_closed_bank_period();
create trigger guard_closed_bank_line before insert on public.practice_bank_lines for each row execute function private.guard_closed_bank_period();
create trigger guard_closed_bank_match before insert on public.practice_bank_line_matches for each row execute function private.guard_closed_bank_period();
create function private.close_bank_period(target_comparison uuid,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); c public.practice_bank_comparisons%rowtype; book numeric; bank numeric; matched bigint; result uuid;
begin
 select * into c from public.practice_bank_comparisons where id=target_comparison;
 if not found or actor is null or actor=c.created_by or not private.can_manage_firm_people(c.firm_id) or (c.account_kind='trust_bank' and not private.trust_pilot_is_enabled()) then raise exception 'Independent closure denied' using errcode='42501';end if;
 if c.account_kind not in ('business_bank','trust_bank') or c.statement_on>(now() at time zone 'Africa/Johannesburg')::date or c.difference_minor<>0 then raise exception 'Invalid closure comparison' using errcode='22023';end if;
 perform private.assert_open_bank_period(c.firm_id,c.account_kind,c.statement_on);
 if exists(select 1 from public.practice_bank_lines l left join public.practice_bank_line_matches m on m.bank_line_id=l.id left join public.practice_business_journals j on j.id=m.journal_id left join public.practice_trust_reviews t on t.entry_id=m.trust_entry_id and t.decision='posted' where l.firm_id=c.firm_id and l.account_kind=c.account_kind and l.bank_date<=c.statement_on and (m.id is null or case when c.account_kind='business_bank' then j.effective_on is null or j.effective_on>c.statement_on else t.posted_on is null or t.posted_on>c.statement_on end)) then raise exception 'Unmatched statement lines or cutoff mismatch' using errcode='22023';end if;
 if c.account_kind='business_bank' then
  if exists(select 1 from public.practice_business_journals j left join public.practice_business_journal_reviews r on r.journal_id=j.id left join public.practice_bank_line_matches m on m.journal_id=j.id left join public.practice_bank_lines l on l.id=m.bank_line_id where j.firm_id=c.firm_id and j.effective_on<=c.statement_on and (j.debit_account='business_bank' or j.credit_account='business_bank') and (r.id is null or (r.decision='posted' and (l.id is null or l.bank_date>c.statement_on)))) then raise exception 'Pending or unmatched book movements' using errcode='22023';end if;
  select coalesce(sum(t.balance_minor),0) into book from public.business_trial_balance(c.firm_id,c.statement_on) t where t.account_code='business_bank';
 else
  if exists(select 1 from public.practice_trust_entries e left join public.practice_trust_reviews r on r.entry_id=e.id left join public.practice_bank_line_matches m on m.trust_entry_id=e.id left join public.practice_bank_lines l on l.id=m.bank_line_id where e.firm_id=c.firm_id and ((e.evidence_on<=c.statement_on and r.id is null) or (r.decision='posted' and r.posted_on<=c.statement_on and (l.id is null or l.bank_date>c.statement_on)))) then raise exception 'Pending or unmatched trust movements' using errcode='22023';end if;
  select coalesce(sum(bank_minor),0) into book from public.trust_principal_balances(c.firm_id,c.statement_on);
 end if;
 select coalesce(sum(signed_minor),0),count(*) into bank,matched from public.practice_bank_lines where firm_id=c.firm_id and account_kind=c.account_kind and bank_date<=c.statement_on;
 if book is distinct from c.book_minor or bank is distinct from c.statement_minor or book is distinct from bank then raise exception 'Stale or incomplete evidence' using errcode='22023';end if;
 insert into public.practice_bank_period_closures(firm_id,account_kind,closed_through,comparison_id,closing_minor,matched_count,closed_by,note) values(c.firm_id,c.account_kind,c.statement_on,c.id,book,matched,actor,btrim(review_note)) returning id into result;
 return result;
end;$$;
create function public.close_bank_period(target_comparison uuid,review_note text) returns uuid language sql security invoker set search_path='' as $$select private.close_bank_period(target_comparison,review_note)$$;
revoke all on function private.close_bank_period(uuid,text),public.close_bank_period(uuid,text) from public,anon,authenticated;
grant execute on function private.close_bank_period(uuid,text),public.close_bank_period(uuid,text) to authenticated;
create trigger bank_period_close_audit after insert on public.practice_bank_period_closures for each row execute function private.audit_practice_change();
commit;
