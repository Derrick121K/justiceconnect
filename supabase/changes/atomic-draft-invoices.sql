-- Candidate migration: atomic draft billing; reviewed and exercised in isolated CI.
-- Promote using the Supabase CLI-generated migration filename only after acceptance.
begin;
create or replace function private.create_practice_invoice_draft(target_matter uuid, items jsonb, tax_cents bigint, target_due date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare actor uuid := auth.uid(); new_id uuid; item jsonb; q numeric; rate bigint; line_amount bigint; subtotal bigint := 0; recipient text; recipient_email text;
begin
  if actor is null or not private.can_bill_practice_matter(target_matter) then
    raise exception 'Billing access denied' using errcode='42501';
  end if;
  if items is null or jsonb_typeof(items) <> 'array' then raise exception 'Invalid items' using errcode='22023'; end if;
  if jsonb_array_length(items) not between 1 and 50 or tax_cents is null or tax_cents not between 0 and 999999999 then raise exception 'Invalid draft input' using errcode='22023'; end if;
  select m.client_name,m.client_email::text into recipient,recipient_email from public.practice_matters m where m.id=target_matter;
  if not found then raise exception 'Billing access denied' using errcode='42501'; end if;
  for item in select value from jsonb_array_elements(items) loop
    if jsonb_typeof(item) <> 'object' or jsonb_typeof(item->'description') is distinct from 'string' or length(btrim(item->>'description')) not between 2 and 500
       or coalesce(item->>'quantity','') !~ '^[0-9]{1,4}([.][0-9]{1,2})?$'
       or coalesce(item->>'unit_minor','') !~ '^[0-9]{1,9}$' then
      raise exception 'Invalid line item' using errcode='22023';
    end if;
    q := (item->>'quantity')::numeric;
    rate := (item->>'unit_minor')::bigint;
    if q <= 0 then raise exception 'Invalid quantity' using errcode='22023'; end if;
    line_amount := round(q*rate)::bigint;
    subtotal := subtotal + line_amount;
  end loop;
  insert into public.practice_invoices(matter_id,client_name,client_email,due_date,subtotal_minor,tax_minor,total_minor,created_by,status)
    values(target_matter,recipient,recipient_email,target_due,subtotal,tax_cents,subtotal+tax_cents,actor,'draft') returning id into new_id;
  for item in select value from jsonb_array_elements(items) loop
    q := (item->>'quantity')::numeric; rate := (item->>'unit_minor')::bigint;
    insert into public.practice_invoice_items(invoice_id,description,quantity,unit_amount_minor,line_total_minor)
    values(new_id,btrim(item->>'description'),q,rate,round(q*rate)::bigint);
  end loop;
  return new_id;
end;
$$;
revoke all on function private.create_practice_invoice_draft(uuid,jsonb,bigint,date) from public,anon;
grant usage on schema private to authenticated;
grant execute on function private.create_practice_invoice_draft(uuid,jsonb,bigint,date) to authenticated;
create or replace function public.create_practice_invoice_draft(target_matter uuid, items jsonb, tax_cents bigint, target_due date)
returns uuid language sql security invoker set search_path = '' as $$
select private.create_practice_invoice_draft(target_matter,items,tax_cents,target_due)
$$;
revoke all on function public.create_practice_invoice_draft(uuid,jsonb,bigint,date) from public,anon;
grant execute on function public.create_practice_invoice_draft(uuid,jsonb,bigint,date) to authenticated;
-- Drafts can only be created by the validated operation; no direct amount or status mutation.
revoke insert,update,delete on public.practice_invoices,public.practice_invoice_items from authenticated,anon,public;
commit;
