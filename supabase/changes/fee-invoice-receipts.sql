-- Controlled fee invoice issuance and manual business receipt allocations.
-- VAT, trust money, refunds and bank execution are intentionally excluded.
begin;
create table public.practice_invoice_issuances(
 id uuid primary key default gen_random_uuid(),
 invoice_id uuid not null unique references public.practice_invoices(id) on delete restrict,
 journal_id uuid not null unique references public.practice_business_journals(id) on delete restrict,
 issued_by uuid not null references public.profiles(id),
 issuer_name text not null,
 issued_at timestamptz not null default now()
);
create table public.practice_business_receipts(
 id uuid primary key default gen_random_uuid(),
 invoice_id uuid not null references public.practice_invoice_issuances(invoice_id) on delete restrict,
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 reference text not null check(length(btrim(reference)) between 2 and 100),
 received_on date not null,
 amount_minor bigint not null check(amount_minor between 1 and 999999999999),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique(firm_id,reference)
);
create table public.practice_business_receipt_reviews(
 id uuid primary key default gen_random_uuid(),
 receipt_id uuid not null unique references public.practice_business_receipts(id) on delete restrict,
 journal_id uuid unique references public.practice_business_journals(id) on delete restrict,
 decision text not null check(decision in ('allocated','rejected')),
 note text not null check(length(btrim(note)) between 5 and 500),
 reviewer_id uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 check((decision='allocated')=(journal_id is not null))
);
alter table public.practice_invoice_issuances enable row level security;
alter table public.practice_business_receipts enable row level security;
alter table public.practice_business_receipt_reviews enable row level security;
revoke all on public.practice_invoice_issuances,public.practice_business_receipts,public.practice_business_receipt_reviews from public,anon,authenticated;
grant select on public.practice_invoice_issuances,public.practice_business_receipts,public.practice_business_receipt_reviews to authenticated;
create policy issuance_read on public.practice_invoice_issuances for select to authenticated using(exists(select 1 from public.practice_invoices i where i.id=invoice_id and private.can_bill_practice_matter(i.matter_id)));
create policy receipt_read on public.practice_business_receipts for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy receipt_review_read on public.practice_business_receipt_reviews for select to authenticated using(exists(select 1 from public.practice_business_receipts r where r.id=receipt_id and private.can_manage_firm_people(r.firm_id)));

-- Reserve system posting references; manual entries may not impersonate them.
alter table public.practice_business_journals add column source_type text not null default 'manual' check(source_type in ('manual','invoice','receipt'));
alter table public.practice_business_journals add column source_id uuid;
alter table public.practice_business_journals add constraint business_source_consistency check((source_type='manual')=(source_id is null));
create unique index business_source_unique on public.practice_business_journals(source_type,source_id) where source_id is not null;
alter table public.practice_business_journals add constraint business_reserved_reference check(source_type<>'manual' or lower(reference) not like 'jc-system:%');
create function private.post_business_source(target_firm uuid,entry_date date,source_kind text,source_key uuid,entry_description text,debit_code text,credit_code text,entry_minor bigint,maker uuid,checker uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare j uuid;
begin
 if maker=checker or checker<>auth.uid() or not private.can_manage_firm_people(target_firm) or source_kind not in ('invoice','receipt') then raise exception 'Posting denied' using errcode='42501';end if;
 insert into public.practice_business_journals(firm_id,effective_on,reference,description,debit_account,credit_account,amount_minor,created_by,source_type,source_id)
 values(target_firm,entry_date,'JC-SYSTEM:'||source_kind||':'||source_key::text,entry_description,debit_code,credit_code,entry_minor,maker,source_kind,source_key) returning id into j;
 insert into public.practice_business_journal_reviews(journal_id,decision,note,reviewer_id) values(j,'posted','Independent source approval',checker);
 return j;
end;$$;
revoke all on function private.post_business_source(uuid,date,text,uuid,text,text,text,bigint,uuid,uuid) from public,anon,authenticated;
create function private.issue_practice_fee_invoice(target_invoice uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); inv public.practice_invoices%rowtype; firm uuid; issuer text; j uuid; new_id uuid; day date:=(now() at time zone 'Africa/Johannesburg')::date;
begin
 select * into inv from public.practice_invoices where id=target_invoice for update;
 if not found or actor is null or not private.can_manage_practice_matter(inv.matter_id) or actor=inv.created_by then raise exception 'Issuance denied' using errcode='42501';end if;
 select m.firm_id,f.legal_name into firm,issuer from public.practice_matters m join public.law_firms f on f.id=m.firm_id where m.id=inv.matter_id;
 if firm is null or not private.can_manage_firm_people(firm) then raise exception 'Verified firm manager required' using errcode='42501';end if;
 if inv.status<>'draft' or inv.issue_date is not null or inv.tax_minor<>0 or inv.total_minor<=0 or inv.total_minor>999999999999 or (inv.due_date is not null and inv.due_date<day) or not exists(select 1 from public.practice_invoice_reviews r where r.invoice_id=inv.id and r.decision='approved' and r.reviewed_total_minor=inv.total_minor and r.reviewer_id=actor) then raise exception 'Approved non-VAT fee invoice required' using errcode='22023';end if;
 if not exists(select 1 from public.practice_invoice_items where invoice_id=inv.id) or (select coalesce(sum(line_total_minor),0) from public.practice_invoice_items where invoice_id=inv.id)<>inv.subtotal_minor or exists(select 1 from public.practice_invoice_items where invoice_id=inv.id and line_total_minor<>round(quantity*unit_amount_minor)::bigint) then raise exception 'Invoice arithmetic mismatch' using errcode='22023';end if;
 j:=private.post_business_source(firm,day,'invoice',inv.id,'Fee invoice '||inv.invoice_number,'accounts_receivable','fee_income',inv.total_minor,inv.created_by,actor);
 insert into public.practice_invoice_issuances(invoice_id,journal_id,issued_by,issuer_name) values(inv.id,j,actor,issuer) returning id into new_id;
 update public.practice_invoices set status='issued',issue_date=day,updated_at=now() where id=inv.id;
 return new_id;
end;$$;
create function private.propose_business_receipt(target_invoice uuid,bank_ref text,receipt_date date,receipt_minor bigint)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); inv public.practice_invoices%rowtype; firm uuid; new_id uuid; allocated numeric;
begin
 select * into inv from public.practice_invoices where id=target_invoice for update;
 if not found or actor is null then raise exception 'Receipt denied' using errcode='42501';end if;
 select firm_id into firm from public.practice_matters where id=inv.matter_id;
 if firm is null or not private.can_manage_firm_people(firm) then raise exception 'Receipt denied' using errcode='42501';end if;
 select coalesce(sum(r.amount_minor),0) into allocated from public.practice_business_receipts r join public.practice_business_receipt_reviews v on v.receipt_id=r.id and v.decision='allocated' where r.invoice_id=inv.id;
 if inv.status not in ('issued','partially_paid','overdue') or not exists(select 1 from public.practice_invoice_issuances where invoice_id=inv.id) or receipt_date is null or receipt_date<inv.issue_date or receipt_date>(now() at time zone 'Africa/Johannesburg')::date or receipt_minor is null or receipt_minor<=0 or receipt_minor>inv.total_minor-allocated then raise exception 'Invalid receipt or outstanding amount' using errcode='22023';end if;
 insert into public.practice_business_receipts(invoice_id,firm_id,reference,received_on,amount_minor,created_by) values(inv.id,firm,btrim(bank_ref),receipt_date,receipt_minor,actor) returning id into new_id;
 return new_id;
end;$$;
create function private.review_business_receipt(target_receipt uuid,review_decision text,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); r public.practice_business_receipts%rowtype; inv public.practice_invoices%rowtype; allocated numeric; j uuid; new_id uuid;
begin
 select * into r from public.practice_business_receipts where id=target_receipt;
 if not found or actor is null or actor=r.created_by or not private.can_manage_firm_people(r.firm_id) then raise exception 'Receipt review denied' using errcode='42501';end if;
 -- Serialize all allocations against the same invoice.
 select * into inv from public.practice_invoices where id=r.invoice_id for update;
 if exists(select 1 from public.practice_business_receipt_reviews where receipt_id=r.id) or review_decision is null or review_decision not in ('allocated','rejected') then raise exception 'Receipt already reviewed or invalid decision' using errcode='22023';end if;
 if review_decision='allocated' then
  select coalesce(sum(x.amount_minor),0) into allocated from public.practice_business_receipts x join public.practice_business_receipt_reviews y on y.receipt_id=x.id and y.decision='allocated' where x.invoice_id=inv.id;
  if inv.status not in ('issued','partially_paid','overdue') or allocated+r.amount_minor>inv.total_minor then raise exception 'Allocation exceeds outstanding amount' using errcode='22023';end if;
  j:=private.post_business_source(r.firm_id,r.received_on,'receipt',r.id,'Business receipt '||r.reference,'business_bank','accounts_receivable',r.amount_minor,r.created_by,actor);
  update public.practice_invoices set status=case when allocated+r.amount_minor=inv.total_minor then 'paid' else 'partially_paid' end,updated_at=now() where id=inv.id;
 end if;
 insert into public.practice_business_receipt_reviews(receipt_id,journal_id,decision,note,reviewer_id) values(r.id,j,review_decision,btrim(review_note),actor) returning id into new_id;
 return new_id;
end;$$;
create function public.issue_practice_fee_invoice(target_invoice uuid) returns uuid language sql security invoker set search_path='' as $$select private.issue_practice_fee_invoice(target_invoice)$$;
create function public.propose_business_receipt(target_invoice uuid,bank_ref text,receipt_date date,receipt_minor bigint) returns uuid language sql security invoker set search_path='' as $$select private.propose_business_receipt(target_invoice,bank_ref,receipt_date,receipt_minor)$$;
create function public.review_business_receipt(target_receipt uuid,review_decision text,review_note text) returns uuid language sql security invoker set search_path='' as $$select private.review_business_receipt(target_receipt,review_decision,review_note)$$;
revoke all on function private.issue_practice_fee_invoice(uuid),private.propose_business_receipt(uuid,text,date,bigint),private.review_business_receipt(uuid,text,text),public.issue_practice_fee_invoice(uuid),public.propose_business_receipt(uuid,text,date,bigint),public.review_business_receipt(uuid,text,text) from public,anon,authenticated;
grant execute on function private.issue_practice_fee_invoice(uuid),private.propose_business_receipt(uuid,text,date,bigint),private.review_business_receipt(uuid,text,text),public.issue_practice_fee_invoice(uuid),public.propose_business_receipt(uuid,text,date,bigint),public.review_business_receipt(uuid,text,text) to authenticated;
create trigger issuance_audit after insert on public.practice_invoice_issuances for each row execute function private.audit_practice_change();
create trigger receipt_audit after insert on public.practice_business_receipts for each row execute function private.audit_practice_change();
create trigger receipt_review_audit after insert on public.practice_business_receipt_reviews for each row execute function private.audit_practice_change();
commit;
