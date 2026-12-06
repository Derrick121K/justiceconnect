begin;
-- Invoker rights preserve existing matter access controls in both queries.
create function public.list_desktop_matter_summaries(target_firm uuid)
returns table(id uuid,matter_number text,title text,status text)
language sql stable security invoker set search_path='' as $$
 select m.id,m.matter_number::text,m.title,m.status::text
 from public.practice_matters m
 where m.firm_id=target_firm
 and exists(select 1 from public.list_my_desktop_modules(target_firm) e where e.module_key='matters')
 order by m.updated_at desc,m.id limit 100
$$;

create function public.list_desktop_diary_summaries(target_firm uuid)
returns table(id uuid,title text,starts_at timestamptz,event_type text)
language sql stable security invoker set search_path='' as $$
 select e.id,e.title,e.starts_at,e.event_type
 from public.practice_events e join public.practice_matters m on m.id=e.matter_id
 where m.firm_id=target_firm and e.status='scheduled' and e.starts_at>=now()
 and exists(select 1 from public.list_my_desktop_modules(target_firm) p where p.module_key='diary')
 order by e.starts_at,e.id limit 100
$$;
revoke all on function public.list_desktop_matter_summaries(uuid),public.list_desktop_diary_summaries(uuid) from public,anon;
grant execute on function public.list_desktop_matter_summaries(uuid),public.list_desktop_diary_summaries(uuid) to authenticated;
commit;
