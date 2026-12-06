-- Windows access is opt-in per verified firm. No new access to web matter data.
begin;
create table private.desktop_entitlements(
 firm_id uuid primary key references public.law_firms(id) on delete cascade,
 enabled boolean not null default false,
 changed_at timestamptz not null default now(),
 changed_by uuid references public.profiles(id) on delete set null
);
alter table private.desktop_entitlements enable row level security;
revoke all on private.desktop_entitlements from public,anon,authenticated;

-- Billing automation will reconcile this private table after provider verification.
-- This migration grants no write access to end users or to platform-admin actions.
create table private.firm_desktop_modules(
 firm_id uuid not null references public.law_firms(id) on delete cascade,
 module_key text not null check (module_key in ('matters','diary','time','documents','billing','people')),
 valid_until timestamptz not null,
 primary key(firm_id,module_key)
);
alter table private.firm_desktop_modules enable row level security;
revoke all on private.firm_desktop_modules from public,anon,authenticated;

create function public.list_my_desktop_firms()
returns table(firm_id uuid, legal_name text)
language sql stable security definer set search_path='' as $$
 select f.id,f.legal_name
 from private.desktop_entitlements e
 join public.law_firms f on f.id=e.firm_id
 join public.firm_members m on m.firm_id=f.id and m.user_id=(select auth.uid())
 join public.profiles p on p.id=m.user_id
 where e.enabled and f.status='active' and f.verification_status='verified'
   and m.status='active' and p.status='active'
   and exists(select 1 from private.firm_desktop_modules fm where fm.firm_id=f.id and fm.valid_until>now())
 order by f.legal_name,f.id
$$;

create function public.list_my_desktop_modules(target_firm uuid)
returns table(module_key text)
language sql stable security definer set search_path='' as $$
 select fm.module_key from private.firm_desktop_modules fm
 where fm.firm_id=target_firm and fm.valid_until>now()
   and exists(select 1 from public.list_my_desktop_firms() f where f.firm_id=target_firm)
 order by fm.module_key
$$;

create function public.list_desktop_entitlement_firms(search_text text default '')
returns table(firm_id uuid, legal_name text, eligible boolean, enabled boolean)
language sql stable security definer set search_path='' as $$
 select f.id,f.legal_name,(f.status='active' and f.verification_status='verified'),
        coalesce(e.enabled,false)
 from public.law_firms f left join private.desktop_entitlements e on e.firm_id=f.id
 where public.is_super_admin()
   and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.status='active')
   and (coalesce(search_text,'')='' or strpos(lower(f.legal_name),lower(left(search_text,100)))>0)
 order by f.legal_name,f.id limit 100
$$;

create function public.set_desktop_entitlement(target_firm uuid, allow_desktop boolean)
returns void language plpgsql security definer set search_path='' as $$
declare
 actor uuid := auth.uid();
 assurance text := nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'aal';
begin
 if actor is null or not public.is_super_admin() or assurance is distinct from 'aal2'
    or not exists(select 1 from public.profiles p where p.id=actor and p.status='active') then
   raise exception 'Desktop access change denied' using errcode='42501';
 end if;
 if target_firm is null or allow_desktop is null then
   raise exception 'Firm and access decision are required' using errcode='22023';
 end if;
 perform 1 from public.law_firms f where f.id=target_firm
   and (not allow_desktop or (f.status='active' and f.verification_status='verified'))
 for update;
 if not found then
   raise exception 'Firm cannot be selected for desktop access' using errcode='22023';
 end if;
 insert into private.desktop_entitlements(firm_id,enabled,changed_by)
 values(target_firm,allow_desktop,actor)
 on conflict(firm_id) do update set enabled=excluded.enabled,changed_by=excluded.changed_by,changed_at=now();
 insert into public.audit_events(actor_user_id,organisation_id,action,resource_type,resource_id)
 values(actor,target_firm,case when allow_desktop then 'desktop_access_granted' else 'desktop_access_revoked' end,'law_firm',target_firm::text);
end
$$;

revoke all on function public.list_my_desktop_firms(), public.list_desktop_entitlement_firms(text),
 public.set_desktop_entitlement(uuid,boolean), public.list_my_desktop_modules(uuid) from public,anon;
grant execute on function public.list_my_desktop_firms(), public.list_desktop_entitlement_firms(text),
 public.set_desktop_entitlement(uuid,boolean), public.list_my_desktop_modules(uuid) to authenticated;
commit;
