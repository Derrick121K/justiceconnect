begin;
create function public.list_desktop_diary_matter_choices(target_firm uuid)
returns table(id uuid,matter_number text,title text)
language sql stable security invoker set search_path='' as $$
 select m.id,m.matter_number::text,m.title from public.practice_matters m
 where m.firm_id=target_firm and m.status not in ('closed','archived')
   and private.can_edit_practice_matter(m.id)
   and exists(select 1 from public.list_my_desktop_modules(target_firm) e where e.module_key='diary')
 order by m.updated_at desc,m.id limit 100
$$;

create function public.create_desktop_court_date(target_firm uuid,target_matter uuid,event_title text,event_start timestamptz,event_end timestamptz)
returns uuid language plpgsql security invoker set search_path='' as $$
declare result uuid;
begin
 if event_title is null or length(btrim(event_title)) not between 2 and 200
    or event_start is null or event_end is null or not isfinite(event_start) or not isfinite(event_end)
    or event_start<now() or event_end<=event_start or event_end>event_start+interval '7 days' then
   raise exception 'Invalid court date' using errcode='22023';
 end if;
 insert into public.practice_events(matter_id,title,event_type,starts_at,ends_at,created_by)
 select m.id,btrim(event_title),'court',event_start,event_end,(select auth.uid())
 from public.practice_matters m where m.id=target_matter and m.firm_id=target_firm
   and m.status not in ('closed','archived')
   and exists(select 1 from public.list_my_desktop_modules(target_firm) e where e.module_key='diary')
 returning id into result;
 if result is null then raise exception 'Court diary not permitted for this matter' using errcode='42501'; end if;
 return result;
end
$$;
revoke all on function public.list_desktop_diary_matter_choices(uuid),
 public.create_desktop_court_date(uuid,uuid,text,timestamptz,timestamptz) from public,anon;
grant execute on function public.list_desktop_diary_matter_choices(uuid),
 public.create_desktop_court_date(uuid,uuid,text,timestamptz,timestamptz) to authenticated;
commit;
