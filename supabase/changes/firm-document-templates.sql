begin;
-- Firm-specific immutable text templates and independently approved generation.
create table public.practice_firm_templates(
 id uuid primary key default gen_random_uuid(),
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 title text not null check(length(btrim(title)) between 2 and 160),
 kind text not null check(kind in ('internal_memo','internal_checklist','client_update')),
 letterhead text not null check(length(letterhead)<=1000),
 template_body text not null check(length(btrim(template_body)) between 5 and 12000),
 previous_id uuid references public.practice_firm_templates(id) on delete restrict,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now()
);
create unique index firm_template_successor on public.practice_firm_templates(previous_id) where previous_id is not null;
create table public.practice_template_reviews(
 id uuid primary key default gen_random_uuid(),
 template_id uuid not null unique references public.practice_firm_templates(id) on delete restrict,
 firm_id uuid not null references public.law_firms(id) on delete restrict,
 reviewer_id uuid not null references public.profiles(id),
 decision text not null check(decision in ('approved','rejected')),
 note text not null check(length(btrim(note)) between 5 and 500),
 created_at timestamptz not null default now()
);
create table public.practice_document_generation(
 id uuid primary key default gen_random_uuid(),
 version_id uuid not null unique references public.practice_document_versions(id) on delete restrict,
 template_id uuid not null references public.practice_firm_templates(id) on delete restrict,
 matter_id uuid not null references public.practice_matters(id) on delete restrict,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now()
);
alter table public.practice_firm_templates enable row level security;
alter table public.practice_template_reviews enable row level security;
alter table public.practice_document_generation enable row level security;
revoke all on public.practice_firm_templates,public.practice_template_reviews,public.practice_document_generation from public,anon,authenticated;
grant select on public.practice_firm_templates,public.practice_template_reviews,public.practice_document_generation to authenticated;
create policy firm_template_read on public.practice_firm_templates for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy template_review_read on public.practice_template_reviews for select to authenticated using(private.can_manage_firm_people(firm_id));
create policy generation_read on public.practice_document_generation for select to authenticated using(private.can_access_practice_matter(matter_id));
create function private.create_firm_template(target_firm uuid,doc_kind text,doc_title text,heading text,body_text text,predecessor uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); new_id uuid; remainder text;
begin
 if actor is null or not private.can_manage_firm_people(target_firm) then raise exception 'Template access denied' using errcode='42501';end if;
 remainder:=regexp_replace(body_text,'\{\{(firm_name|matter_number|matter_title|client_name|prepared_on)\}\}','','g');
 if remainder is null or remainder ~ '[{}]' then raise exception 'Unknown or malformed merge field' using errcode='22023';end if;
 if predecessor is not null and not exists(select 1 from public.practice_firm_templates t where t.id=predecessor and t.firm_id=target_firm and t.kind=doc_kind) then raise exception 'Invalid template predecessor' using errcode='22023';end if;
 insert into public.practice_firm_templates(firm_id,title,kind,letterhead,template_body,previous_id,created_by) values(target_firm,btrim(doc_title),doc_kind,btrim(heading),btrim(body_text),predecessor,actor) returning id into new_id;
 return new_id;
end;$$;
create function private.review_firm_template(target_template uuid,review_decision text,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); t public.practice_firm_templates%rowtype;new_id uuid;
begin
 select * into t from public.practice_firm_templates where id=target_template;
 if not found or actor is null or actor=t.created_by or not private.can_manage_firm_people(t.firm_id) then raise exception 'Independent template review denied' using errcode='42501';end if;
 insert into public.practice_template_reviews(template_id,firm_id,reviewer_id,decision,note) values(t.id,t.firm_id,actor,review_decision,btrim(review_note)) returning id into new_id;
 return new_id;
end;$$;
create function private.generate_matter_document(target_matter uuid,target_template uuid,previous_version uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); t public.practice_firm_templates%rowtype; m public.practice_matters%rowtype; firm_name text; rendered text:=''; token text[]; new_id uuid;
begin
 if actor is null or not private.can_edit_practice_matter(target_matter) then raise exception 'Matter generation denied' using errcode='42501';end if;
 select * into m from public.practice_matters where id=target_matter;
 select * into t from public.practice_firm_templates where id=target_template;
 if not found or m.firm_id is null or t.firm_id<>m.firm_id or not private.can_manage_firm_people(t.firm_id) or not exists(select 1 from public.practice_template_reviews r where r.template_id=t.id and r.decision='approved') then raise exception 'Approved same-firm template required' using errcode='42501';end if;
 if exists(select 1 from public.practice_firm_templates n join public.practice_template_reviews r on r.template_id=n.id and r.decision='approved' where n.previous_id=t.id) then raise exception 'Template superseded' using errcode='22023';end if;
 select legal_name into firm_name from public.law_firms where id=m.firm_id;
 -- One pass, literal replacements: merge data cannot introduce a second substitution.
 for token in select regexp_matches(t.template_body,'(\{\{[a-z_]+\}\}|[^{}]+)','g') loop
  rendered:=rendered||case token[1] when '{{firm_name}}' then firm_name when '{{matter_number}}' then m.matter_number when '{{matter_title}}' then m.title when '{{client_name}}' then m.client_name when '{{prepared_on}}' then ((now() at time zone 'Africa/Johannesburg')::date)::text else token[1] end;
 end loop;
 rendered:=firm_name||E'\n'||t.letterhead||E'\n\n'||rendered;
 new_id:=private.save_practice_document_version(target_matter,t.kind,t.title,rendered,previous_version);
 insert into public.practice_document_generation(version_id,template_id,matter_id,created_by) values(new_id,t.id,target_matter,actor);
 return new_id;
end;$$;
create function public.create_firm_template(target_firm uuid,doc_kind text,doc_title text,heading text,body_text text,predecessor uuid) returns uuid language sql security invoker set search_path='' as $$select private.create_firm_template(target_firm,doc_kind,doc_title,heading,body_text,predecessor)$$;
create function public.review_firm_template(target_template uuid,review_decision text,review_note text) returns uuid language sql security invoker set search_path='' as $$select private.review_firm_template(target_template,review_decision,review_note)$$;
create function public.generate_matter_document(target_matter uuid,target_template uuid,previous_version uuid) returns uuid language sql security invoker set search_path='' as $$select private.generate_matter_document(target_matter,target_template,previous_version)$$;
revoke all on function private.create_firm_template(uuid,text,text,text,text,uuid),private.review_firm_template(uuid,text,text),private.generate_matter_document(uuid,uuid,uuid),public.create_firm_template(uuid,text,text,text,text,uuid),public.review_firm_template(uuid,text,text),public.generate_matter_document(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function private.create_firm_template(uuid,text,text,text,text,uuid),private.review_firm_template(uuid,text,text),private.generate_matter_document(uuid,uuid,uuid),public.create_firm_template(uuid,text,text,text,text,uuid),public.review_firm_template(uuid,text,text),public.generate_matter_document(uuid,uuid,uuid) to authenticated;
create trigger firm_template_audit after insert on public.practice_firm_templates for each row execute function private.audit_practice_change();
create trigger template_review_audit after insert on public.practice_template_reviews for each row execute function private.audit_practice_change();
create trigger generation_audit after insert on public.practice_document_generation for each row execute function private.audit_practice_change();
commit;
