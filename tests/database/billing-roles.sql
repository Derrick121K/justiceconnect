begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ac000000-0000-4000-8000-000000000001','billing@example.invalid',now(),'{}'),
('ac000000-0000-4000-8000-000000000002','outsider-billing@example.invalid',now(),'{}');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by)
values ('ac000000-0000-4000-8000-000000000010','Fictional billing matter','Test client','ac000000-0000-4000-8000-000000000001','ac000000-0000-4000-8000-000000000001');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('ac000000-0000-4000-8000-000000000010','ac000000-0000-4000-8000-000000000001','billing','ac000000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$declare draft_id uuid; begin
 if exists(select 1 from public.practice_matters where id='ac000000-0000-4000-8000-000000000010') then raise exception 'Billing-only user saw matter';end if;
 draft_id := public.create_practice_invoice_draft('ac000000-0000-4000-8000-000000000010','[{"description":"Service A","quantity":"1.50","unit_minor":"101"},{"description":"Service B","quantity":"2","unit_minor":"250"}]',20,null);
 if not exists(select 1 from public.practice_invoices where id=draft_id and subtotal_minor=652 and tax_minor=20 and total_minor=672 and status='draft' and issue_date is null) then raise exception 'Draft total mismatch';end if;
 if (select count(*) from public.practice_invoice_items where invoice_id=draft_id)<>2 then raise exception 'Missing lines';end if;
 begin update public.practice_invoices set status='issued' where id=draft_id;raise exception 'Direct update unexpectedly allowed';exception when insufficient_privilege then null;end;
 begin perform public.create_practice_invoice_draft('ac000000-0000-4000-8000-000000000010','[{"description":"Bad","quantity":"0","unit_minor":"500"}]',0,null);raise exception 'Invalid quantity accepted';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000002',true);
do $$begin
 if exists(select 1 from public.practice_invoices where matter_id='ac000000-0000-4000-8000-000000000010') then raise exception 'Cross-tenant billing read';end if;
 begin perform public.create_practice_invoice_draft('ac000000-0000-4000-8000-000000000010','[{"description":"Service A","quantity":"1","unit_minor":"101"}]',0,null);raise exception 'Cross-tenant draft creation';exception when insufficient_privilege then null;end;
end$$;
rollback;
