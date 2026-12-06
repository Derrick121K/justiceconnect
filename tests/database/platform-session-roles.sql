begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('aec00000-0000-4000-8000-000000000001','session-admin@example.invalid',now(),'{}'),
('aec00000-0000-4000-8000-000000000002','session-other@example.invalid',now(),'{}');
insert into public.user_roles(user_id,role) values('aec00000-0000-4000-8000-000000000001','super_admin');
insert into auth.sessions(id,user_id) values
('aec00000-0000-4000-8000-000000000011','aec00000-0000-4000-8000-000000000001'),
('aec00000-0000-4000-8000-000000000012','aec00000-0000-4000-8000-000000000002');
insert into auth.mfa_factors(id,user_id,status) values('aec00000-0000-4000-8000-000000000021','aec00000-0000-4000-8000-000000000001','verified');
set local role authenticated;
select set_config('request.jwt.claim.sub','aec00000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aec00000-0000-4000-8000-000000000011"}',true);
do $$begin if not public.platform_session_verified() or not public.is_super_admin() then raise exception 'Live verified session denied';end if;end$$;
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aec00000-0000-4000-8000-000000000012"}',true);
do $$begin if public.platform_session_verified() or public.is_super_admin() then raise exception 'Foreign session accepted';end if;end$$;
select set_config('request.jwt.claims','{"aal":"aal1","session_id":"aec00000-0000-4000-8000-000000000011"}',true);
do $$begin if public.platform_session_verified() or public.is_super_admin() then raise exception 'AAL1 session accepted';end if;end$$;
select set_config('request.jwt.claims','{"aal":"aal2","session_id":"aec00000-0000-4000-8000-000000000011"}',true);
reset role;
delete from auth.mfa_factors where user_id='aec00000-0000-4000-8000-000000000001';
set local role authenticated;
do $$begin if public.platform_session_verified() or public.is_super_admin() then raise exception 'Removed factor accepted';end if;end$$;
reset role;
insert into auth.mfa_factors(id,user_id,status) values('aec00000-0000-4000-8000-000000000022','aec00000-0000-4000-8000-000000000001','verified');
delete from auth.sessions where id='aec00000-0000-4000-8000-000000000011';
set local role authenticated;
do $$begin if public.platform_session_verified() or public.is_super_admin() then raise exception 'Revoked session accepted';end if;end$$;
rollback;
