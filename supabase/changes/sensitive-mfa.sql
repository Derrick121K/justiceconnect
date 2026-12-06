begin;
create function private.sensitive_session_verified() returns boolean language sql stable security definer set search_path='' as $$
 select private.has_live_mfa_session() and exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')
$$;
create function public.sensitive_session_verified() returns boolean language sql security invoker set search_path='' as $$select private.sensitive_session_verified()$$;
revoke all on function private.sensitive_session_verified(),public.sensitive_session_verified() from public,anon,authenticated;
grant execute on function private.sensitive_session_verified(),public.sensitive_session_verified() to authenticated;
create function private.guard_sensitive_mfa() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if not private.sensitive_session_verified() then raise exception 'Verified MFA session required for sensitive operation' using errcode='42501';end if;
 return new;
end;$$;
revoke all on function private.guard_sensitive_mfa() from public,anon,authenticated;
create trigger require_sensitive_mfa before insert on public.practice_business_journal_reviews for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_invoice_reviews for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_invoice_issuances for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_business_receipt_reviews for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_bank_line_matches for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_bank_period_closures for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_trust_reviews for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_trust_interest_reviews for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_trust_coverage_checks for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_payroll_reviews for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_issued_payslips for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_signature_requests for each row execute function private.guard_sensitive_mfa();
create trigger require_sensitive_mfa before insert on public.practice_signature_outcomes for each row execute function private.guard_sensitive_mfa();
commit;
