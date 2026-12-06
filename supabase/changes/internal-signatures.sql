begin;
-- Ordinary authenticated electronic sign-off for internal receipt/review ONLY.
-- No contractual execution, external recipients, witnessing, accreditation or advanced signature.
create table public.practice_signature_requests(
 id uuid primary key default gen_random_uuid(),
 version_id uuid not null references public.practice_document_versions(id) on delete restrict,
 matter_id uuid not null references public.practice_matters(id) on delete restrict,
 signer_id uuid not null references public.profiles(id) on delete restrict,
 requested_by uuid not null references public.profiles(id) on delete restrict,
 content_hash text not null check(content_hash ~ '^[0-9a-f]{64}$'),
 purpose text not null default 'internal_receipt_only' check(purpose='internal_receipt_only'),
 expires_at timestamptz not null,
 created_at timestamptz not null default now(),
 check(signer_id<>requested_by),
 unique(version_id,signer_id)
);
create table public.practice_signature_outcomes(
 id uuid primary key default gen_random_uuid(),
 request_id uuid not null unique references public.practice_signature_requests(id) on delete restrict,
 matter_id uuid not null references public.practice_matters(id) on delete restrict,
 actor_id uuid not null references public.profiles(id) on delete restrict,
 decision text not null check(decision in ('signed','declined','cancelled')),
 content_hash text not null check(content_hash ~ '^[0-9a-f]{64}$'),
 typed_name text,
 consent_text text,
 note text not null default '' check(length(note)<=500),
 created_at timestamptz not null default now(),
 check((decision='signed' and typed_name is not null and length(btrim(typed_name)) between 2 and 160 and consent_text='I electronically sign to acknowledge receipt and review of this exact internal document only. I do not execute a legal instrument.') or (decision<>'signed' and typed_name is null and consent_text is null))
);
alter table public.practice_signature_requests enable row level security;
alter table public.practice_signature_outcomes enable row level security;
revoke all on public.practice_signature_requests,public.practice_signature_outcomes from public,anon,authenticated;
grant select on public.practice_signature_requests,public.practice_signature_outcomes to authenticated;
create policy signature_request_read on public.practice_signature_requests for select to authenticated using(private.can_access_practice_matter(matter_id) and (signer_id=auth.uid() or private.can_manage_practice_matter(matter_id)));
create policy signature_outcome_read on public.practice_signature_outcomes for select to authenticated using(exists(select 1 from public.practice_signature_requests r where r.id=request_id and private.can_access_practice_matter(r.matter_id) and (r.signer_id=auth.uid() or private.can_manage_practice_matter(r.matter_id))));
-- Serialize new successor versions with signing, so an outdated request cannot be signed after replacement.
create function private.lock_signature_predecessor() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.previous_version_id is not null then perform 1 from public.practice_document_versions where id=new.previous_version_id for update;end if;
 return new;
end;$$;
revoke all on function private.lock_signature_predecessor() from public,anon,authenticated;
create trigger signature_predecessor_lock before insert on public.practice_document_versions for each row execute function private.lock_signature_predecessor();
create function private.request_internal_signature(target_version uuid,target_signer uuid,valid_days integer)
returns uuid language plpgsql security definer set search_path='' as $$
declare d public.practice_document_versions%rowtype; actor uuid:=auth.uid(); result uuid;
begin
 select * into d from public.practice_document_versions where id=target_version for update;
 if not found or actor is null or actor=target_signer or not private.can_manage_practice_matter(d.matter_id) then raise exception 'Signature request denied' using errcode='42501';end if;
 if d.document_kind not in ('internal_memo','internal_checklist','client_update') or valid_days is null or valid_days not between 1 and 30 or exists(select 1 from public.practice_document_versions where previous_version_id=d.id) or not exists(select 1 from public.practice_document_acknowledgements a where a.version_id=d.id and a.content_hash=d.content_hash) then raise exception 'Current reviewed document required' using errcode='22023';end if;
 if not exists(select 1 from public.practice_matter_members mm join public.profiles p on p.id=mm.user_id join auth.users u on u.id=mm.user_id where mm.matter_id=d.matter_id and mm.user_id=target_signer and mm.active and mm.permission in ('read','edit','manage') and p.status='active' and u.email_confirmed_at is not null) then raise exception 'Verified active matter member required' using errcode='42501';end if;
 insert into public.practice_signature_requests(version_id,matter_id,signer_id,requested_by,content_hash,expires_at) values(d.id,d.matter_id,target_signer,actor,d.content_hash,now()+make_interval(days=>valid_days)) returning id into result;
 return result;
end;$$;
create function private.respond_internal_signature(target_request uuid,response text,expected_hash text,signer_name text,accepted boolean,response_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare r public.practice_signature_requests%rowtype; actor uuid:=auth.uid(); d public.practice_document_versions%rowtype; result uuid;
begin
 select * into r from public.practice_signature_requests where id=target_request;
 if not found or actor is null then raise exception 'Signature action denied' using errcode='42501';end if;
 select * into d from public.practice_document_versions where id=r.version_id for update;
 perform 1 from public.practice_signature_requests where id=r.id for update;
 if response='cancelled' then
  if not private.can_manage_practice_matter(r.matter_id) then raise exception 'Cancellation denied' using errcode='42501';end if;
 elsif response in ('signed','declined') then
  if actor<>r.signer_id or not private.can_access_practice_matter(r.matter_id) or not exists(select 1 from public.practice_matter_members mm join auth.users u on u.id=mm.user_id where mm.matter_id=r.matter_id and mm.user_id=actor and mm.active and mm.permission in ('read','edit','manage') and u.email_confirmed_at is not null) then raise exception 'Signer access denied' using errcode='42501';end if;
  if r.expires_at<=now() or exists(select 1 from public.practice_document_versions where previous_version_id=d.id) or expected_hash is distinct from d.content_hash or expected_hash is distinct from r.content_hash then raise exception 'Expired, superseded or mismatched request' using errcode='22023';end if;
  if response='signed' and (accepted is distinct from true or signer_name is null or length(btrim(signer_name)) not between 2 and 160) then raise exception 'Explicit signing consent required' using errcode='22023';end if;
 else raise exception 'Invalid response' using errcode='22023';
 end if;
 if exists(select 1 from public.practice_signature_outcomes where request_id=r.id) then raise exception 'Request already resolved' using errcode='22023';end if;
 insert into public.practice_signature_outcomes(request_id,matter_id,actor_id,decision,content_hash,typed_name,consent_text,note)
 values(r.id,r.matter_id,actor,response,r.content_hash,case when response='signed' then btrim(signer_name) end,case when response='signed' then 'I electronically sign to acknowledge receipt and review of this exact internal document only. I do not execute a legal instrument.' end,coalesce(btrim(response_note),'')) returning id into result;
 return result;
end;$$;
create function public.request_internal_signature(target_version uuid,target_signer uuid,valid_days integer) returns uuid language sql security invoker set search_path='' as $$select private.request_internal_signature(target_version,target_signer,valid_days)$$;
create function public.respond_internal_signature(target_request uuid,response text,expected_hash text,signer_name text,accepted boolean,response_note text) returns uuid language sql security invoker set search_path='' as $$select private.respond_internal_signature(target_request,response,expected_hash,signer_name,accepted,response_note)$$;
revoke all on function private.request_internal_signature(uuid,uuid,integer),private.respond_internal_signature(uuid,text,text,text,boolean,text),public.request_internal_signature(uuid,uuid,integer),public.respond_internal_signature(uuid,text,text,text,boolean,text) from public,anon,authenticated;
grant execute on function private.request_internal_signature(uuid,uuid,integer),private.respond_internal_signature(uuid,text,text,text,boolean,text),public.request_internal_signature(uuid,uuid,integer),public.respond_internal_signature(uuid,text,text,text,boolean,text) to authenticated;
create trigger signature_request_audit after insert on public.practice_signature_requests for each row execute function private.audit_practice_change();
create trigger signature_outcome_audit after insert on public.practice_signature_outcomes for each row execute function private.audit_practice_change();
commit;
