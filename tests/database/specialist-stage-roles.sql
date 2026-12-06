begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
('ae800000-0000-4000-8000-000000000001','stage-maker@example.invalid',now(),'{}'),
('ae800000-0000-4000-8000-000000000002','stage-reviewer@example.invalid',now(),'{}'),
('ae800000-0000-4000-8000-000000000003','stage-outsider@example.invalid',now(),'{}');
insert into public.practice_matters(id,title,client_name,responsible_user_id,created_by) values
('ae800000-0000-4000-8000-000000000010','Fictional case','Test client','ae800000-0000-4000-8000-000000000001','ae800000-0000-4000-8000-000000000001'),
('ae800000-0000-4000-8000-000000000011','Other case','Test other client','ae800000-0000-4000-8000-000000000003','ae800000-0000-4000-8000-000000000003');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by) values
('ae800000-0000-4000-8000-000000000010','ae800000-0000-4000-8000-000000000001','manage','ae800000-0000-4000-8000-000000000001'),
('ae800000-0000-4000-8000-000000000010','ae800000-0000-4000-8000-000000000002','manage','ae800000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','ae800000-0000-4000-8000-000000000001',true);
select set_config('jc.run',public.start_specialist_workflow('ae800000-0000-4000-8000-000000000010','litigation')::text,true);
select set_config('jc.stage',(select id::text from public.practice_workflow_stages where run_id=current_setting('jc.run')::uuid and position=1),true);
select set_config('jc.stage2',(select id::text from public.practice_workflow_stages where run_id=current_setting('jc.run')::uuid and position=2),true);
insert into public.practice_specialist_records(matter_id,kind,title) values
('ae800000-0000-4000-8000-000000000010','court_case','Fictional court evidence'),
('ae800000-0000-4000-8000-000000000010','pleading','Fictional pleading');
update public.practice_specialist_records set status='awaiting_review' where matter_id='ae800000-0000-4000-8000-000000000010';
select set_config('jc.evidence',(select id::text from public.practice_specialist_records where kind='court_case' and matter_id='ae800000-0000-4000-8000-000000000010'),true);
select set_config('jc.evidence2',(select id::text from public.practice_specialist_records where kind='pleading' and matter_id='ae800000-0000-4000-8000-000000000010'),true);
select public.schedule_specialist_stage(current_setting('jc.stage')::uuid,'2026-12-31','Fictional reviewed date');
do $$begin
 if public.start_specialist_workflow('ae800000-0000-4000-8000-000000000010','litigation')::text<>current_setting('jc.run') then raise exception 'Duplicate run';end if;
 if (select count(*) from public.practice_workflow_stages where run_id=current_setting('jc.run')::uuid)<>4 then raise exception 'Incorrect stage count';end if;
 begin perform public.submit_specialist_stage(current_setting('jc.stage2')::uuid,current_setting('jc.evidence2')::uuid,'Skipped stage');raise exception 'Stage skipped';exception when invalid_parameter_value then null;end;
 begin perform public.submit_specialist_stage(current_setting('jc.stage')::uuid,current_setting('jc.evidence2')::uuid,'Wrong evidence');raise exception 'Wrong evidence accepted';exception when invalid_parameter_value then null;end;
end$$;
select set_config('jc.sub',public.submit_specialist_stage(current_setting('jc.stage')::uuid,current_setting('jc.evidence')::uuid,'Fictional evidence ready')::text,true);
do $$begin
 begin perform public.review_specialist_stage(current_setting('jc.sub')::uuid,'approved','Own review');raise exception 'Self review accepted';exception when insufficient_privilege then null;end;
end$$;
update public.practice_specialist_records set title='Changed evidence' where id=current_setting('jc.evidence')::uuid;
select set_config('request.jwt.claim.sub','ae800000-0000-4000-8000-000000000002',true);
do $$begin
 begin perform public.review_specialist_stage(current_setting('jc.sub')::uuid,'approved','Stale review');raise exception 'Stale evidence approved';exception when invalid_parameter_value then null;end;
end$$;
select public.review_specialist_stage(current_setting('jc.sub')::uuid,'rejected','Evidence changed');
select set_config('request.jwt.claim.sub','ae800000-0000-4000-8000-000000000001',true);
select set_config('jc.sub2',public.submit_specialist_stage(current_setting('jc.stage')::uuid,current_setting('jc.evidence')::uuid,'Corrected evidence')::text,true);
select set_config('request.jwt.claim.sub','ae800000-0000-4000-8000-000000000002',true);
select public.review_specialist_stage(current_setting('jc.sub2')::uuid,'approved','Verified revised evidence');
select set_config('request.jwt.claim.sub','ae800000-0000-4000-8000-000000000001',true);
select public.submit_specialist_stage(current_setting('jc.stage2')::uuid,current_setting('jc.evidence2')::uuid,'Next approved stage');
do $$begin
 begin perform public.schedule_specialist_stage(current_setting('jc.stage')::uuid,'2027-01-01','Change approved deadline');raise exception 'Approved deadline changed';exception when invalid_parameter_value then null;end;
end$$;
select set_config('request.jwt.claim.sub','ae800000-0000-4000-8000-000000000003',true);
do $$begin
 if exists(select 1 from public.practice_workflow_runs) or exists(select 1 from public.practice_workflow_stages) or exists(select 1 from public.practice_workflow_submissions) or exists(select 1 from public.practice_workflow_decisions) then raise exception 'Cross-matter workflow exposure';end if;
 begin perform public.start_specialist_workflow('ae800000-0000-4000-8000-000000000010','litigation');raise exception 'Unauthorised start';exception when insufficient_privilege then null;end;
end$$;
rollback;
