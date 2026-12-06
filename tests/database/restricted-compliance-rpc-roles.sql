begin;
do $$declare sig text; begin
 foreach sig in array array['search_practitioner_directory(text,text,text,boolean,integer,uuid)','review_practitioner(uuid,text)','review_law_firm(uuid,text)','review_practitioner_credential(uuid,text,date)'] loop
  if not exists(select 1 from pg_proc where oid=to_regprocedure('public.'||sig) and not prosecdef) then raise exception 'Missing invoker wrapper: %',sig;end if;
  if not exists(select 1 from pg_proc where oid=to_regprocedure('private.'||sig) and prosecdef) then raise exception 'Missing restricted implementation: %',sig;end if;
  if sig like 'review_%' and (has_function_privilege('anon','public.'||sig,'execute') or has_function_privilege('anon','private.'||sig,'execute')) then raise exception 'Anonymous review access: %',sig;end if;
  if not has_function_privilege('authenticated','public.'||sig,'execute') then raise exception 'Authenticated RPC contract missing: %',sig;end if;
 end loop;
end$$;
set local role anon;
select count(*) from public.search_practitioner_directory();
reset role;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values('aef00000-0000-4000-8000-000000000001','rpc-aal1-admin@example.invalid',now(),'{}');
insert into public.user_roles(user_id,role) values('aef00000-0000-4000-8000-000000000001','super_admin');
set local role authenticated;
select set_config('request.jwt.claim.sub','aef00000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"aal":"aal1"}',true);
do $$begin
 begin perform public.review_practitioner('aef00000-0000-4000-8000-000000000099','verified');raise exception 'AAL1 review accepted';exception when insufficient_privilege then null;end;
 begin perform public.review_law_firm('aef00000-0000-4000-8000-000000000099','verified');raise exception 'AAL1 firm review accepted';exception when insufficient_privilege then null;end;
 begin perform public.review_practitioner_credential('aef00000-0000-4000-8000-000000000099','verified',null);raise exception 'AAL1 credential review accepted';exception when insufficient_privilege then null;end;
end$$;
rollback;
