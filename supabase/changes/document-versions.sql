-- Immutable matter document versions and internal acknowledgement evidence.
-- Not a qualified/advanced electronic signature or execution service.
begin;
create table public.practice_document_versions(
 id uuid primary key default gen_random_uuid(),
 matter_id uuid not null references public.practice_matters(id) on delete restrict,
 document_kind text not null check(document_kind in ('client_update','internal_memo','internal_checklist')),
 title text not null check(length(btrim(title)) between 2 and 160),
 body text not null check(length(btrim(body)) between 5 and 20000),
 previous_version_id uuid references public.practice_document_versions(id) on delete restrict,
 content_hash text not null check(content_hash ~ '^[0-9a-f]{64}$'),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now()
);
create unique index practice_document_version_successor on public.practice_document_versions(previous_version_id) where previous_version_id is not null;
create index practice_document_version_matter on public.practice_document_versions(matter_id,created_at desc);
create table public.practice_document_acknowledgements(
 id uuid primary key default gen_random_uuid(),
 version_id uuid not null references public.practice_document_versions(id) on delete restrict,
 signer_id uuid not null references public.profiles(id),
 content_hash text not null,
 acknowledgement text not null check(acknowledgement='internal_review_only'),
 created_at timestamptz not null default now(),
 unique(version_id,signer_id)
);
alter table public.practice_document_versions enable row level security;
alter table public.practice_document_acknowledgements enable row level security;
revoke all on public.practice_document_versions,public.practice_document_acknowledgements from public,anon,authenticated;
grant select on public.practice_document_versions,public.practice_document_acknowledgements to authenticated;
create policy version_read on public.practice_document_versions for select to authenticated using(private.can_access_practice_matter(matter_id));
create policy acknowledgement_read on public.practice_document_acknowledgements for select to authenticated using(exists(select 1 from public.practice_document_versions d where d.id=version_id and private.can_access_practice_matter(d.matter_id)));
create function private.save_practice_document_version(target_matter uuid,kind text,doc_title text,doc_body text,previous_version uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid();new_id uuid; h text;
begin
 if actor is null or not private.can_edit_practice_matter(target_matter) then raise exception 'Document write denied' using errcode='42501';end if;
 if previous_version is not null and not exists(select 1 from public.practice_document_versions d where d.id=previous_version and d.matter_id=target_matter and d.document_kind=kind) then raise exception 'Invalid predecessor' using errcode='22023';end if;
 h:=encode(sha256(convert_to(jsonb_build_array(kind,btrim(doc_title),btrim(doc_body))::text,'UTF8')),'hex');
 insert into public.practice_document_versions(matter_id,document_kind,title,body,previous_version_id,content_hash,created_by) values(target_matter,kind,btrim(doc_title),btrim(doc_body),previous_version,h,actor) returning id into new_id;
 return new_id;
end;$$;
create function private.acknowledge_practice_document(target_version uuid,expected_hash text,accepted boolean)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); d public.practice_document_versions%rowtype;new_id uuid;
begin
 select * into d from public.practice_document_versions where id=target_version;
 if not found or actor is null or not private.can_manage_practice_matter(d.matter_id) or actor=d.created_by then raise exception 'Independent internal review denied' using errcode='42501';end if;
 if accepted is distinct from true or expected_hash is distinct from d.content_hash then raise exception 'Version acknowledgement mismatch' using errcode='22023';end if;
 insert into public.practice_document_acknowledgements(version_id,signer_id,content_hash,acknowledgement) values(d.id,actor,d.content_hash,'internal_review_only') returning id into new_id;
 return new_id;
end;$$;
create function public.save_practice_document_version(target_matter uuid,kind text,doc_title text,doc_body text,previous_version uuid)
returns uuid language sql security invoker set search_path='' as $$select private.save_practice_document_version(target_matter,kind,doc_title,doc_body,previous_version)$$;
create function public.acknowledge_practice_document(target_version uuid,expected_hash text,accepted boolean)
returns uuid language sql security invoker set search_path='' as $$select private.acknowledge_practice_document(target_version,expected_hash,accepted)$$;
revoke all on function private.save_practice_document_version(uuid,text,text,text,uuid),private.acknowledge_practice_document(uuid,text,boolean),public.save_practice_document_version(uuid,text,text,text,uuid),public.acknowledge_practice_document(uuid,text,boolean) from public,anon,authenticated;
grant execute on function private.save_practice_document_version(uuid,text,text,text,uuid),private.acknowledge_practice_document(uuid,text,boolean),public.save_practice_document_version(uuid,text,text,text,uuid),public.acknowledge_practice_document(uuid,text,boolean) to authenticated;
create trigger practice_document_version_audit after insert on public.practice_document_versions for each row execute function private.audit_practice_change();
create trigger practice_document_ack_audit after insert on public.practice_document_acknowledgements for each row execute function private.audit_practice_change();
commit;
