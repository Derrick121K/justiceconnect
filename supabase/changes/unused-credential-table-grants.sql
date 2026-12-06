begin;
-- FFC verification uses practitioner_credentials. This unused legacy table
-- has no client RLS policies. Keep it closed at both RLS and privilege layers.
alter table public.fidelity_fund_certificates enable row level security;
revoke all privileges on table public.fidelity_fund_certificates from public,anon,authenticated;
commit;
