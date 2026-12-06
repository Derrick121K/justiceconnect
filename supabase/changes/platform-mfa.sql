begin;
-- Require AAL2 and an active profile for platform-wide privileged role checks.
-- Ordinary self-service roles are unaffected. No production bypass.
create or replace function private.has_role(required_role public.membership_role,target_org uuid default null)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.user_roles r where r.user_id=auth.uid() and r.role=required_role and (target_org is null or r.organisation_id=target_org))
 and (required_role not in ('super_admin','compliance_officer') or
 (coalesce(auth.jwt()->>'aal','')='aal2' and exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')))
$$;
create or replace function private.is_super_admin()
returns boolean language sql stable security definer set search_path='' as $$
 select private.has_role('super_admin'::public.membership_role,null)
$$;
-- Distinct raw entitlement used solely to allow the owner to enroll/challenge.
create function private.platform_mfa_required() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from public.user_roles r join public.profiles p on p.id=r.user_id where r.user_id=auth.uid() and p.status='active' and r.role in ('super_admin','compliance_officer'))
$$;
create function public.platform_mfa_required() returns boolean language sql stable security invoker set search_path='' as $$select private.platform_mfa_required()$$;
revoke all on function private.platform_mfa_required(),public.platform_mfa_required() from public,anon,authenticated;
grant execute on function private.platform_mfa_required(),public.platform_mfa_required() to authenticated;
commit;
