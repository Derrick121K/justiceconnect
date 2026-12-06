begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('aeb00000-0000-4000-8000-000000000001','mfa-admin@example.invalid',now(),'{}'),
('aeb00000-0000-4000-8000-000000000002','mfa-reviewer@example.invalid',now(),'{}'),
('aeb00000-0000-4000-8000-000000000003','mfa-client@example.invalid',now(),'{}');
insert into public.user_roles(user_id,role) values('aeb00000-0000-4000-8000-000000000001','super_admin'),('aeb00000-0000-4000-8000-000000000002','compliance_officer');
set local role authenticated;
select set_config('request.jwt.claim.sub','aeb00000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"aal":"aal1"}',true);
do $$begin
 if not public.platform_mfa_required() or public.is_super_admin() or public.has_role('super_admin') then raise exception 'AAL1 admin permitted or enrollment blocked';end if;
end$$;
select set_config('request.jwt.claims','{"aal":"aal2"}',true);
do $$begin if not public.is_super_admin() or not public.has_role('super_admin') then raise exception 'AAL2 admin denied';end if;end$$;
select set_config('request.jwt.claim.sub','aeb00000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"aal":"aal1"}',true);
do $$begin if not public.platform_mfa_required() or public.has_role('compliance_officer') then raise exception 'AAL1 reviewer permitted';end if;end$$;
select set_config('request.jwt.claims','{"aal":"aal2"}',true);
do $$begin if not public.has_role('compliance_officer') or public.is_super_admin() then raise exception 'Invalid AAL2 reviewer privileges';end if;end$$;
select set_config('request.jwt.claim.sub','aeb00000-0000-4000-8000-000000000003',true);
do $$begin if public.platform_mfa_required() or public.is_super_admin() or public.has_role('compliance_officer') then raise exception 'Ordinary account elevated';end if;end$$;
rollback;
