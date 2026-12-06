-- Internal invoice approval only: does not issue tax invoices or move money.
begin;
create table public.practice_invoice_reviews(
 id uuid primary key default gen_random_uuid(),
 invoice_id uuid not null references public.practice_invoices(id) on delete restrict unique,
 reviewer_id uuid not null references public.profiles(id),
 decision text not null check(decision in ('approved','rejected')),
 note text not null check(length(btrim(note)) between 5 and 2000),
 reviewed_total_minor bigint not null check(reviewed_total_minor>=0),
 created_at timestamptz not null default now()
);
alter table public.practice_invoice_reviews enable row level security;
revoke all on public.practice_invoice_reviews from public,anon,authenticated;
grant select on public.practice_invoice_reviews to authenticated;
create policy invoice_review_read on public.practice_invoice_reviews for select to authenticated using(
 exists(select 1 from public.practice_invoices i where i.id=invoice_id and private.can_bill_practice_matter(i.matter_id))
);
create function private.review_practice_invoice(target_invoice uuid,review_decision text,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); inv public.practice_invoices%rowtype; total bigint; line_count bigint; review_id uuid;
begin
 if actor is null then raise exception 'Review denied' using errcode='42501';end if;
 select * into inv from public.practice_invoices where id=target_invoice for update;
 if not found or not private.can_manage_practice_matter(inv.matter_id) or inv.created_by=actor then raise exception 'Review denied' using errcode='42501';end if;
 if inv.status<>'draft' or exists(select 1 from public.practice_invoice_reviews where invoice_id=target_invoice) or review_decision is null or review_decision not in ('approved','rejected') or review_note is null or length(btrim(review_note)) not between 5 and 2000 then raise exception 'Invalid invoice review' using errcode='22023';end if;
 select coalesce(sum(line_total_minor),0),count(*) into total,line_count from public.practice_invoice_items where invoice_id=target_invoice;
 if line_count=0 or total<>inv.subtotal_minor or inv.total_minor<>inv.subtotal_minor+inv.tax_minor or exists(select 1 from public.practice_invoice_items where invoice_id=target_invoice and line_total_minor<>round(quantity*unit_amount_minor)::bigint) then raise exception 'Invoice arithmetic mismatch' using errcode='22023';end if;
 insert into public.practice_invoice_reviews(invoice_id,reviewer_id,decision,note,reviewed_total_minor) values(target_invoice,actor,review_decision,btrim(review_note),inv.total_minor) returning id into review_id;
 return review_id;
end;
$$;
revoke all on function private.review_practice_invoice(uuid,text,text) from public,anon,authenticated;
grant execute on function private.review_practice_invoice(uuid,text,text) to authenticated;
create function public.review_practice_invoice(target_invoice uuid,review_decision text,review_note text)
returns uuid language sql security invoker set search_path='' as $$
 select private.review_practice_invoice(target_invoice,review_decision,review_note)
$$;
revoke all on function public.review_practice_invoice(uuid,text,text) from public,anon,authenticated;
grant execute on function public.review_practice_invoice(uuid,text,text) to authenticated;
create trigger invoice_review_audit after insert on public.practice_invoice_reviews for each row execute function private.audit_practice_change();
commit;
