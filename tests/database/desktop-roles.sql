begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae000000-0000-4000-8000-000000000001','desktop-admin@example.invalid',now(),'{}'),
('ae000000-0000-4000-8000-000000000002','desktop-firm-a@example.invalid',now(),'{}'),
('ae000000-0000-4000-8000-000000000003','desktop-firm-b@example.invalid',now(),'{}');
update public.profiles set status='active' where id in ('ae000000-0000-4000-8000-000000000001','ae000000-0000-4000-8000-000000000002','ae000000-0000-4000-8000-000000000003');
insert into public.user_roles(user_id,role) values ('ae000000-0000-4000-8000-000000000001','super_admin') on conflict do nothing;
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('ae000000-0000-4000-8000-000000000010','Fictional Desktop Firm A','ae000000-0000-4000-8000-000000000002','active','verified'),
('ae000000-0000-4000-8000-000000000011','Fictional Desktop Firm B','ae000000-0000-4000-8000-000000000003','active','verified');
insert into private.firm_desktop_modules values
('ae000000-0000-4000-8000-000000000010','matters',now()+interval '1 day'),
('ae000000-0000-4000-8000-000000000010','diary',now()+interval '1 day'),
('ae000000-0000-4000-8000-000000000010','billing',now()-interval '1 day'),
('ae000000-0000-4000-8000-000000000011','documents',now()+interval '1 day');
set local role authenticated;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"aal":"aal2"}',true);
do $$begin
 if exists(select 1 from public.list_my_desktop_firms()) then raise exception 'Unapproved firm admitted';end if;
 begin perform public.set_desktop_entitlement('ae000000-0000-4000-8000-000000000010',true);raise exception 'Firm owner granted own access';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"aal":"aal1"}',true);
do $$begin
 begin perform public.set_desktop_entitlement('ae000000-0000-4000-8000-000000000010',true);raise exception 'Admin grant without MFA';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claims','{"aal":"aal2"}',true);
select public.set_desktop_entitlement('ae000000-0000-4000-8000-000000000010',true);
select public.set_desktop_entitlement('ae000000-0000-4000-8000-000000000011',true);
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000002',true);
do $$begin
 if (select array_agg(module_key order by module_key) from public.list_my_desktop_modules('ae000000-0000-4000-8000-000000000010')) is distinct from array['diary','matters'] then raise exception 'Wrong modules for Firm A';end if;
 if exists(select 1 from public.list_my_desktop_modules('ae000000-0000-4000-8000-000000000011')) then raise exception 'Cross-firm module disclosure';end if;
end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000001',true);
select public.set_desktop_entitlement('ae000000-0000-4000-8000-000000000010',false);
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000002',true);
do $$begin
 if exists(select 1 from public.list_my_desktop_modules('ae000000-0000-4000-8000-000000000010')) then raise exception 'Revoked access still returns modules';end if;
end$$;
reset role;
do $$begin
 if (select count(*) from public.audit_events where organisation_id='ae000000-0000-4000-8000-000000000010' and action in ('desktop_access_granted','desktop_access_revoked'))<>2 then raise exception 'Missing audit events';end if;
end$$;
rollback;
