begin;
do $$declare role_name text; privilege_name text; begin
 foreach role_name in array array['anon','authenticated'] loop
  foreach privilege_name in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(role_name,'public.fidelity_fund_certificates',privilege_name) then raise exception 'Unexpected legacy FFC grant: % %',role_name,privilege_name;end if;
  end loop;
 end loop;
 if not (select relrowsecurity from pg_class where oid='public.fidelity_fund_certificates'::regclass) then raise exception 'FFC RLS disabled';end if;
end$$;
rollback;
