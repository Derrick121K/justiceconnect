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
insert into public.practice_matters(id,firm_id,title,client_name,responsible_user_id,created_by) values
('ae000000-0000-4000-8000-000000000020','ae000000-0000-4000-8000-000000000010','Fictional matter A','Fictional Client A','ae000000-0000-4000-8000-000000000002','ae000000-0000-4000-8000-000000000002'),
('ae000000-0000-4000-8000-000000000021','ae000000-0000-4000-8000-000000000011','Fictional matter B','Fictional Client B','ae000000-0000-4000-8000-000000000003','ae000000-0000-4000-8000-000000000003');
insert into public.practice_events(matter_id,title,event_type,starts_at,ends_at,created_by) values
('ae000000-0000-4000-8000-000000000020','Fictional hearing A','court',now()+interval '1 day',now()+interval '1 day 1 hour','ae000000-0000-4000-8000-000000000002'),
('ae000000-0000-4000-8000-000000000021','Fictional hearing B','court',now()+interval '1 day',now()+interval '1 day 1 hour','ae000000-0000-4000-8000-000000000003');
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
 if (select array_agg(title) from public.list_desktop_matter_summaries('ae000000-0000-4000-8000-000000000010')) is distinct from array['Fictional matter A'] then raise exception 'Wrong matters for Firm A';end if;
 if (select array_agg(title) from public.list_desktop_diary_summaries('ae000000-0000-4000-8000-000000000010')) is distinct from array['Fictional hearing A'] then raise exception 'Wrong events for Firm A';end if;
 if exists(select 1 from public.list_desktop_matter_summaries('ae000000-0000-4000-8000-000000000011')) or exists(select 1 from public.list_desktop_diary_summaries('ae000000-0000-4000-8000-000000000011')) then raise exception 'Cross-firm record disclosure';end if;
 if (select count(*) from public.list_desktop_diary_matter_choices('ae000000-0000-4000-8000-000000000010'))<>1 then raise exception 'Missing matter option';end if;
 perform public.create_desktop_court_date('ae000000-0000-4000-8000-000000000010','ae000000-0000-4000-8000-000000000020','New test court date',now()+interval '2 days',now()+interval '49 hours');
 if not exists(select 1 from public.list_desktop_diary_summaries('ae000000-0000-4000-8000-000000000010') where title='New test court date') then raise exception 'Court date was not saved';end if;
 begin
   perform public.create_desktop_court_date('ae000000-0000-4000-8000-000000000010','ae000000-0000-4000-8000-000000000021','Denied test court date',now()+interval '2 days',now()+interval '49 hours');
   raise exception 'Cross-firm date accepted';
 exception when insufficient_privilege then null; end;
end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000001',true);
select public.set_desktop_entitlement('ae000000-0000-4000-8000-000000000010',false);
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000002',true);
do $$begin
 if exists(select 1 from public.list_my_desktop_modules('ae000000-0000-4000-8000-000000000010')) then raise exception 'Revoked access still returns modules';end if;
 if exists(select 1 from public.list_desktop_matter_summaries('ae000000-0000-4000-8000-000000000010')) or exists(select 1 from public.list_desktop_diary_summaries('ae000000-0000-4000-8000-000000000010')) then raise exception 'Revoked access still returns records';end if;
 begin
   perform public.create_desktop_court_date('ae000000-0000-4000-8000-000000000010','ae000000-0000-4000-8000-000000000020','Revoked test court date',now()+interval '2 days',now()+interval '49 hours');
   raise exception 'Revoked user could write a court date';
 exception when insufficient_privilege then null; end;
end$$;
reset role;
do $$begin
 if (select count(*) from public.audit_events where organisation_id='ae000000-0000-4000-8000-000000000010' and action in ('desktop_access_granted','desktop_access_revoked'))<>2 then raise exception 'Missing audit events';end if;
end$$;
rollback;
