begin;
-- For privileged role checks, a signed AAL2 claim alone is insufficient after logout.
-- Check the session still belongs to the authenticated user and a verified factor remains.
create function private.has_live_mfa_session()
returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null
 and coalesce(auth.jwt()->>'aal','')='aal2'
 and exists(select 1 from auth.sessions s where s.id::text=auth.jwt()->>'session_id' and s.user_id=auth.uid())
 and exists(select 1 from auth.mfa_factors f where f.user_id=auth.uid() and f.status='verified')
$$;
revoke all on function private.has_live_mfa_session() from public,anon,authenticated;
create or replace function private.has_role(required_role public.membership_role,target_org uuid default null)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.user_roles r where r.user_id=auth.uid() and r.role=required_role and (target_org is null or r.organisation_id=target_org))
 and (required_role not in ('super_admin','compliance_officer') or
 (private.has_live_mfa_session() and exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')))
$$;
create function private.platform_session_verified()
returns boolean language sql stable security definer set search_path='' as $$
 select private.platform_mfa_required() and private.has_live_mfa_session()
$$;
create function public.platform_session_verified()
returns boolean language sql stable security invoker set search_path='' as $$select private.platform_session_verified()$$;
revoke all on function private.platform_session_verified(),public.platform_session_verified() from public,anon,authenticated;
grant execute on function private.platform_session_verified(),public.platform_session_verified() to authenticated;
commit;
