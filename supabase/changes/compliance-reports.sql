-- Candidate change; test in isolated database before creating a hosted migration.
begin;
-- Existing owner-only RLS policies continue to restrict notification reads.
grant select on public.notifications to authenticated;
create function private.is_active_report_account() returns boolean language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active')
$$;
create function private.can_review_compliance_reports() returns boolean language sql stable security definer set search_path='' as $$
  select private.is_active_report_account() and (private.is_super_admin() or private.has_role('compliance_officer'::public.membership_role))
$$;
revoke all on function private.is_active_report_account(),private.can_review_compliance_reports() from public,anon,authenticated;
grant execute on function private.is_active_report_account(),private.can_review_compliance_reports() to authenticated;

create table public.compliance_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null references public.profiles(id) on delete restrict,
 category text not null check(category in ('service_complaint','professional_conduct','privacy','security_incident','other')),
 subject text not null check(length(btrim(subject)) between 5 and 160),
 description text not null check(length(btrim(description)) between 20 and 4000),
 urgency text not null check(urgency in ('normal','high','critical')),
 status text not null default 'submitted' check(status in ('submitted','investigating','resolved','closed')),
 public_response text not null default '' check(length(public_response)<=2000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index compliance_reports_reporter_idx on public.compliance_reports(reporter_id,created_at desc);
create index compliance_reports_queue_idx on public.compliance_reports(status,created_at);
create table public.compliance_report_reviews(
 id uuid primary key default gen_random_uuid(),
 report_id uuid not null references public.compliance_reports(id) on delete restrict,
 reviewer_id uuid not null references public.profiles(id) on delete restrict,
 prior_status text not null check(prior_status in ('submitted','investigating','resolved')),
 new_status text not null check(new_status in ('investigating','resolved','closed')),
 investigation_note text not null check(length(btrim(investigation_note)) between 10 and 4000),
 reporter_response text not null check(length(btrim(reporter_response)) between 5 and 2000),
 created_at timestamptz not null default now()
);
create index compliance_report_reviews_report_idx on public.compliance_report_reviews(report_id,created_at);
alter table public.compliance_reports enable row level security;
alter table public.compliance_report_reviews enable row level security;
revoke all on public.compliance_reports,public.compliance_report_reviews from public,anon,authenticated;
grant select on public.compliance_reports,public.compliance_report_reviews to authenticated;
create policy report_read on public.compliance_reports for select to authenticated using(
 (select private.is_active_report_account()) and (reporter_id=(select auth.uid()) or (select private.can_review_compliance_reports()))
);
create policy review_read on public.compliance_report_reviews for select to authenticated using((select private.can_review_compliance_reports()));

create function private.submit_compliance_report(report_category text,report_subject text,report_description text,report_urgency text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); created_id uuid;
begin
 if not private.is_active_report_account() then raise exception 'Report access denied' using errcode='42501'; end if;
 if report_category is null or report_category not in ('service_complaint','professional_conduct','privacy','security_incident','other') or report_urgency is null or report_urgency not in ('normal','high','critical') or report_subject is null or length(btrim(report_subject)) not between 5 and 160 or report_description is null or length(btrim(report_description)) not between 20 and 4000 then
  raise exception 'Invalid report details' using errcode='22023';
 end if;
 -- Serialize per reporter to stop concurrent submissions bypassing the daily limit.
 perform pg_advisory_xact_lock(hashtextextended(actor::text,781));
 if (select count(*) from public.compliance_reports where reporter_id=actor and created_at>=now()-interval '24 hours')>=10 then
   raise exception 'Daily submission limit reached' using errcode='22023';
 end if;
 insert into public.compliance_reports(reporter_id,category,subject,description,urgency)
 values(actor,report_category,btrim(report_subject),btrim(report_description),report_urgency) returning id into created_id;
 insert into public.audit_events(actor_user_id,action,resource_type,resource_id,metadata)
 values(actor,'compliance.report.submitted','compliance_report',created_id::text,jsonb_build_object('category',report_category));
 return created_id;
end;
$$;
create function private.review_compliance_report(target_report uuid,expected_status text,next_status text,internal_note text,external_response text)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); target public.compliance_reports%rowtype;
begin
 if not private.can_review_compliance_reports() then raise exception 'Review access denied' using errcode='42501'; end if;
 if target_report is null or expected_status is null or next_status is null or internal_note is null or external_response is null or length(btrim(internal_note)) not between 10 and 4000 or length(btrim(external_response)) not between 5 and 2000 then raise exception 'Invalid review details' using errcode='22023';end if;
 select * into target from public.compliance_reports where id=target_report for update;
 if not found or target.reporter_id=actor then raise exception 'Review access denied' using errcode='42501'; end if;
 if target.status<>expected_status or not (
 (target.status='submitted' and next_status='investigating') or
 (target.status='investigating' and next_status='resolved') or
 (target.status='resolved' and next_status in ('investigating','closed'))
 ) then raise exception 'Invalid status transition' using errcode='22023'; end if;
 insert into public.compliance_report_reviews(report_id,reviewer_id,prior_status,new_status,investigation_note,reporter_response)
 values(target_report,actor,target.status,next_status,btrim(internal_note),btrim(external_response));
 update public.compliance_reports set status=next_status,public_response=btrim(external_response),updated_at=now() where id=target_report;
 insert into public.notifications(user_id,category,title,body,action_url)
 values(target.reporter_id,'compliance','Report status updated','Your report has a new status or response. Sign in to view the details.','/dashboard/reports/'||target_report::text);
 insert into public.audit_events(actor_user_id,action,resource_type,resource_id,metadata)
 values(actor,'compliance.report.reviewed','compliance_report',target_report::text,jsonb_build_object('prior_status',target.status,'new_status',next_status));
 return target_report;
end;
$$;
revoke all on function private.submit_compliance_report(text,text,text,text),private.review_compliance_report(uuid,text,text,text,text) from public,anon,authenticated;
grant execute on function private.submit_compliance_report(text,text,text,text),private.review_compliance_report(uuid,text,text,text,text) to authenticated;
create function public.submit_compliance_report(report_category text,report_subject text,report_description text,report_urgency text)
returns uuid language sql security invoker set search_path='' as $$
 select private.submit_compliance_report(report_category,report_subject,report_description,report_urgency)
$$;
create function public.review_compliance_report(target_report uuid,expected_status text,next_status text,internal_note text,external_response text)
returns uuid language sql security invoker set search_path='' as $$
 select private.review_compliance_report(target_report,expected_status,next_status,internal_note,external_response)
$$;
revoke all on function public.submit_compliance_report(text,text,text,text),public.review_compliance_report(uuid,text,text,text,text) from public,anon,authenticated;
grant execute on function public.submit_compliance_report(text,text,text,text),public.review_compliance_report(uuid,text,text,text,text) to authenticated;
commit;
