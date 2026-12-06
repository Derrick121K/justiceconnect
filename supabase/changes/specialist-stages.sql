begin;
-- Internal staged matter workflows; no automated legal determinations or filing.
create table private.specialist_stage_catalog(
 workflow_code text not null,
 position smallint not null check(position>0),
 label text not null,
 evidence_kind text not null,
 primary key(workflow_code,position)
);
revoke all on private.specialist_stage_catalog from public,anon,authenticated;
insert into private.specialist_stage_catalog(workflow_code,position,label,evidence_kind) values
('litigation',1,'Court and mandate review','court_case'),
('litigation',2,'Pleadings review','pleading'),
('litigation',3,'Evidence review','evidence'),
('litigation',4,'Outcome and order review','court_order'),
('collections',1,'Debt and mandate verification','debtor'),
('collections',2,'Demand review','demand'),
('collections',3,'Response or repayment review','repayment'),
('collections',4,'Collection outcome review','collection'),
('conveyancing',1,'Transfer instructions','transfer'),
('conveyancing',2,'Clearance review','clearance'),
('conveyancing',3,'Lodgement evidence','lodgement'),
('conveyancing',4,'Registration evidence','registration'),
('estates',1,'Asset inventory review','estate_asset'),
('estates',2,'Liability review','estate_liability'),
('estates',3,'Beneficiary review','beneficiary'),
('estates',4,'Distribution review','distribution'),
('wills',1,'Instructions and draft review','will_review'),
('wills',2,'Execution requirements review','will_review'),
('wills',3,'Custody evidence review','will_review'),
('property',1,'Property instructions','rental_property'),
('property',2,'Lease review','lease'),
('property',3,'Inspection and maintenance review','inspection'),
('property',4,'Charge review','rental_charge'),
('schemes',1,'Unit and governance review','scheme_unit'),
('schemes',2,'Levy review','levy'),
('schemes',3,'Notice review','scheme_notice'),
('schemes',4,'Resolution review','scheme_resolution'),
('commercial',1,'Contract instructions','contract'),
('commercial',2,'Negotiation review','contract'),
('commercial',3,'Execution and obligations review','contract'),
('employment',1,'Mandate and records review','employment'),
('employment',2,'Forum and evidence review','employment'),
('employment',3,'Resolution review','employment'),
('family',1,'Mandate and confidentiality review','family'),
('family',2,'Evidence and procedure review','family'),
('family',3,'Outcome review','family'),
('criminal',1,'Mandate and case review','criminal'),
('criminal',2,'Evidence and hearing review','criminal'),
('criminal',3,'Outcome and follow-up review','criminal'),
('immigration',1,'Instructions and eligibility review','immigration'),
('immigration',2,'Application evidence review','immigration'),
('immigration',3,'Submission and outcome review','immigration');
create table public.practice_workflow_runs(
 id uuid primary key default gen_random_uuid(),
 matter_id uuid not null references public.practice_matters(id) on delete restrict,
 workflow_code text not null,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 unique(matter_id,workflow_code),unique(id,matter_id)
);
create table public.practice_workflow_stages(
 id uuid primary key default gen_random_uuid(),
 run_id uuid not null,
 matter_id uuid not null,
 position smallint not null check(position>0),
 label text not null,
 evidence_kind text not null,
 due_on date,
 deadline_basis text check(length(deadline_basis)<=500),
 unique(run_id,position),unique(id,matter_id),
 foreign key(run_id,matter_id) references public.practice_workflow_runs(id,matter_id) on delete restrict,
 check((due_on is null)=(deadline_basis is null))
);
create table public.practice_workflow_submissions(
 id uuid primary key default gen_random_uuid(),
 stage_id uuid not null,
 matter_id uuid not null,
 evidence_id uuid not null references public.practice_specialist_records(id) on delete restrict,
 evidence_snapshot jsonb not null,
 note text not null check(length(btrim(note)) between 5 and 1000),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 foreign key(stage_id,matter_id) references public.practice_workflow_stages(id,matter_id) on delete restrict,
 unique(id,matter_id)
);
create table public.practice_workflow_decisions(
 id uuid primary key default gen_random_uuid(),
 submission_id uuid not null unique,
 matter_id uuid not null,
 decision text not null check(decision in ('approved','rejected')),
 note text not null check(length(btrim(note)) between 5 and 1000),
 reviewer_id uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 foreign key(submission_id,matter_id) references public.practice_workflow_submissions(id,matter_id) on delete restrict
);
create index workflow_submission_stage_idx on public.practice_workflow_submissions(stage_id,created_at);
alter table public.practice_workflow_runs enable row level security;
alter table public.practice_workflow_stages enable row level security;
alter table public.practice_workflow_submissions enable row level security;
alter table public.practice_workflow_decisions enable row level security;
revoke all on public.practice_workflow_runs,public.practice_workflow_stages,public.practice_workflow_submissions,public.practice_workflow_decisions from public,anon,authenticated;
grant select on public.practice_workflow_runs,public.practice_workflow_stages,public.practice_workflow_submissions,public.practice_workflow_decisions to authenticated;
create policy workflow_run_read on public.practice_workflow_runs for select to authenticated using(private.can_access_practice_matter(matter_id));
create policy workflow_stage_read on public.practice_workflow_stages for select to authenticated using(private.can_access_practice_matter(matter_id));
create policy workflow_submission_read on public.practice_workflow_submissions for select to authenticated using(private.can_access_practice_matter(matter_id));
create policy workflow_decision_read on public.practice_workflow_decisions for select to authenticated using(private.can_access_practice_matter(matter_id));
create function private.start_specialist_workflow(target_matter uuid,workflow_name text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); new_id uuid;
begin
 if actor is null or not private.can_edit_practice_matter(target_matter) then raise exception 'Workflow access denied' using errcode='42501';end if;
 if not exists(select 1 from private.specialist_stage_catalog c where c.workflow_code=workflow_name) then raise exception 'Unknown workflow' using errcode='22023';end if;
 insert into public.practice_workflow_runs(matter_id,workflow_code,created_by) values(target_matter,workflow_name,actor) on conflict(matter_id,workflow_code) do nothing returning id into new_id;
 if new_id is null then select id into new_id from public.practice_workflow_runs where matter_id=target_matter and workflow_code=workflow_name;return new_id;end if;
 insert into public.practice_workflow_stages(run_id,matter_id,position,label,evidence_kind)
 select new_id,target_matter,c.position,c.label,c.evidence_kind from private.specialist_stage_catalog c where c.workflow_code=workflow_name;
 return new_id;
end;$$;
create function private.schedule_specialist_stage(target_stage uuid,deadline date,basis text)
returns uuid language plpgsql security definer set search_path='' as $$
declare s public.practice_workflow_stages%rowtype; actor uuid:=auth.uid();
begin
 select * into s from public.practice_workflow_stages where id=target_stage for update;
 if not found or actor is null or not private.can_edit_practice_matter(s.matter_id) then raise exception 'Stage access denied' using errcode='42501';end if;
 if deadline is null or basis is null or length(btrim(basis)) not between 5 and 500 or exists(select 1 from public.practice_workflow_submissions x left join public.practice_workflow_decisions d on d.submission_id=x.id where x.stage_id=s.id and (d.id is null or d.decision='approved')) then raise exception 'Invalid or locked deadline' using errcode='22023';end if;
 update public.practice_workflow_stages set due_on=deadline,deadline_basis=btrim(basis) where id=s.id;
 return s.id;
end;$$;
create function private.submit_specialist_stage(target_stage uuid,target_evidence uuid,submission_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare s public.practice_workflow_stages%rowtype; e public.practice_specialist_records%rowtype; actor uuid:=auth.uid(); new_id uuid;
begin
 select * into s from public.practice_workflow_stages where id=target_stage for update;
 if not found or actor is null or not private.can_edit_practice_matter(s.matter_id) then raise exception 'Stage submission denied' using errcode='42501';end if;
 if exists(select 1 from public.practice_workflow_stages p where p.run_id=s.run_id and p.position<s.position and not exists(select 1 from public.practice_workflow_submissions x join public.practice_workflow_decisions d on d.submission_id=x.id and d.decision='approved' where x.stage_id=p.id)) then raise exception 'Prior stage not approved' using errcode='22023';end if;
 if exists(select 1 from public.practice_workflow_submissions x left join public.practice_workflow_decisions d on d.submission_id=x.id where x.stage_id=s.id and (d.id is null or d.decision='approved')) then raise exception 'Stage already submitted or approved' using errcode='22023';end if;
 select * into e from public.practice_specialist_records where id=target_evidence and matter_id=s.matter_id and kind=s.evidence_kind and status in ('awaiting_review','completed');
 if not found then raise exception 'Matching matter evidence required' using errcode='22023';end if;
 if exists(select 1 from public.practice_workflow_submissions x join public.practice_workflow_stages p on p.id=x.stage_id join public.practice_workflow_decisions d on d.submission_id=x.id and d.decision='approved' where p.run_id=s.run_id and x.evidence_id=e.id) then raise exception 'Use distinct evidence for each stage' using errcode='22023';end if;
 insert into public.practice_workflow_submissions(stage_id,matter_id,evidence_id,evidence_snapshot,note,created_by)
 values(s.id,s.matter_id,e.id,to_jsonb(e),btrim(submission_note),actor) returning id into new_id;
 return new_id;
end;$$;
create function private.review_specialist_stage(target_submission uuid,review_decision text,review_note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare x public.practice_workflow_submissions%rowtype; actor uuid:=auth.uid(); new_id uuid;
begin
 select * into x from public.practice_workflow_submissions where id=target_submission;
 if not found or actor is null or not private.can_manage_practice_matter(x.matter_id) or actor=x.created_by then raise exception 'Independent stage review denied' using errcode='42501';end if;
 perform 1 from public.practice_workflow_stages where id=x.stage_id for update;
 if exists(select 1 from public.practice_workflow_decisions where submission_id=x.id) then raise exception 'Already reviewed' using errcode='22023';end if;
 if review_decision='approved' and not exists(select 1 from public.practice_specialist_records e where e.id=x.evidence_id and to_jsonb(e)=x.evidence_snapshot) then raise exception 'Evidence changed; reject and resubmit' using errcode='22023';end if;
 insert into public.practice_workflow_decisions(submission_id,matter_id,decision,note,reviewer_id) values(x.id,x.matter_id,review_decision,btrim(review_note),actor) returning id into new_id;
 return new_id;
end;$$;
create function public.start_specialist_workflow(target_matter uuid,workflow_name text) returns uuid language sql security invoker set search_path='' as $$select private.start_specialist_workflow(target_matter,workflow_name)$$;
create function public.schedule_specialist_stage(target_stage uuid,deadline date,basis text) returns uuid language sql security invoker set search_path='' as $$select private.schedule_specialist_stage(target_stage,deadline,basis)$$;
create function public.submit_specialist_stage(target_stage uuid,target_evidence uuid,submission_note text) returns uuid language sql security invoker set search_path='' as $$select private.submit_specialist_stage(target_stage,target_evidence,submission_note)$$;
create function public.review_specialist_stage(target_submission uuid,review_decision text,review_note text) returns uuid language sql security invoker set search_path='' as $$select private.review_specialist_stage(target_submission,review_decision,review_note)$$;
revoke all on function private.start_specialist_workflow(uuid,text),private.schedule_specialist_stage(uuid,date,text),private.submit_specialist_stage(uuid,uuid,text),private.review_specialist_stage(uuid,text,text),public.start_specialist_workflow(uuid,text),public.schedule_specialist_stage(uuid,date,text),public.submit_specialist_stage(uuid,uuid,text),public.review_specialist_stage(uuid,text,text) from public,anon,authenticated;
grant execute on function private.start_specialist_workflow(uuid,text),private.schedule_specialist_stage(uuid,date,text),private.submit_specialist_stage(uuid,uuid,text),private.review_specialist_stage(uuid,text,text),public.start_specialist_workflow(uuid,text),public.schedule_specialist_stage(uuid,date,text),public.submit_specialist_stage(uuid,uuid,text),public.review_specialist_stage(uuid,text,text) to authenticated;
create trigger workflow_run_audit after insert on public.practice_workflow_runs for each row execute function private.audit_practice_change();
create trigger workflow_stage_audit after insert or update on public.practice_workflow_stages for each row execute function private.audit_practice_change();
create trigger workflow_submission_audit after insert on public.practice_workflow_submissions for each row execute function private.audit_practice_change();
create trigger workflow_decision_audit after insert on public.practice_workflow_decisions for each row execute function private.audit_practice_change();
commit;
