begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae000000-0000-4000-8000-000000000001','reporter@example.invalid',now(),'{}'),
('ae000000-0000-4000-8000-000000000002','reviewer@example.invalid',now(),'{}'),
('ae000000-0000-4000-8000-000000000003','unrelated@example.invalid',now(),'{}'),
('ae000000-0000-4000-8000-000000000004','suspended@example.invalid',now(),'{}');
insert into public.user_roles(user_id,role) values('ae000000-0000-4000-8000-000000000002','compliance_officer'),('ae000000-0000-4000-8000-000000000004','compliance_officer');
update public.profiles set status='suspended' where id='ae000000-0000-4000-8000-000000000004';
set local role authenticated;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000001',true);
select public.submit_compliance_report('security_incident','Fictional security report','Fictional description for isolated compliance testing','high');
do $$begin
 if (select count(*) from public.compliance_reports)<>1 then raise exception 'Reporter cannot read own report';end if;
 begin
  perform public.review_compliance_report((select id from public.compliance_reports limit 1),'submitted','investigating','Unauthorised note','Unauthorised response');
  raise exception 'Reporter reviewed own case';
 exception when insufficient_privilege then null;end;
 begin update public.compliance_reports set status='closed';raise exception 'Direct status write allowed';exception when insufficient_privilege then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000003',true);
do $$begin if exists(select 1 from public.compliance_reports) or exists(select 1 from public.compliance_report_reviews) then raise exception 'Unrelated account accessed complaint';end if;end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000004',true);
do $$begin if exists(select 1 from public.compliance_reports) then raise exception 'Suspended reviewer accessed reports';end if;end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000002',true);
do $$declare report uuid;begin
 select id into report from public.compliance_reports where reporter_id='ae000000-0000-4000-8000-000000000001';
 if report is null then raise exception 'Reviewer cannot see report';end if;
 begin perform public.review_compliance_report(report,'submitted','closed','Invalid transition note','Invalid response');raise exception 'Illegal transition allowed';exception when invalid_parameter_value then null;end;
 perform public.review_compliance_report(report,'submitted','investigating','Private investigation notes','We have begun our review.');
 perform public.review_compliance_report(report,'investigating','resolved','Private resolution notes','Review complete.');
 begin perform public.review_compliance_report(report,'investigating','resolved','Stale investigation notes','Stale response');raise exception 'Stale review accepted';exception when invalid_parameter_value then null;end;
 if (select count(*) from public.compliance_report_reviews where report_id=report)<>2 then raise exception 'Missing review history';end if;
end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000001',true);
do $$begin
 if exists(select 1 from public.compliance_report_reviews) then raise exception 'Reporter accessed private investigation';end if;
 if not exists(select 1 from public.compliance_reports where status='resolved' and public_response='Review complete.') then raise exception 'Reporter update missing';end if;
 if (select count(*) from public.notifications where category='compliance')<>2 then raise exception 'Report notifications missing';end if;
end$$;
select set_config('request.jwt.claim.sub','ae000000-0000-4000-8000-000000000003',true);
do $$begin if exists(select 1 from public.notifications where category='compliance') then raise exception 'Unrelated account saw report notifications';end if;end$$;
reset role;
do $$begin if (select count(*) from public.audit_events where action in ('compliance.report.submitted','compliance.report.reviewed'))<>3 then raise exception 'Compliance audit missing';end if;end$$;
rollback;
