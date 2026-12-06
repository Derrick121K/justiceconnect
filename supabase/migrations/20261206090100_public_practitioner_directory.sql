-- Publish only the directory projection, even for staff viewing the public site.
create function public.search_practitioner_directory(
  search_text text default '', location_text text default '', practice_text text default '',
  remote_only boolean default false, page_offset integer default 0, profile_id uuid default null
) returns table (
  id uuid, public_name text, practitioner_type text, biography text, years_experience integer,
  accepts_remote_matters boolean, practice_names text[], location_names text[]
) language sql stable security definer set search_path = '' as $$
  select p.id, p.public_name, p.practitioner_type::text, p.biography, p.years_experience::integer,
         p.accepts_remote_matters, areas.names, coverage.names
  from public.practitioners p
  join public.profiles owner on owner.id = p.user_id and owner.status = 'active'
  cross join lateral (
    select array(select a.name from public.practitioner_practice_areas l
      join public.practice_areas a on a.id=l.practice_area_id and a.is_active
      where l.practitioner_id=p.id order by a.name) as names
  ) areas
  cross join lateral (
    select array(select distinct label from public.practitioner_service_areas s
      left join public.places town on town.id=s.place_id
      left join public.municipalities city on city.id=coalesce(s.municipality_id,town.municipality_id)
      left join public.provinces province on province.id=coalesce(s.province_id,town.province_id,city.province_id)
      cross join lateral unnest(array[town.name,city.name,province.name]) label
      where s.practitioner_id=p.id and label is not null order by label) as names
  ) coverage
  where p.verification_status='verified' and p.profile_visibility
    and private.has_current_practitioner_credential(p.id)
    and (profile_id is null or profile_id=p.id)
    and (not remote_only or p.accepts_remote_matters)
    and strpos(lower(concat_ws(' ',p.public_name,p.biography,array_to_string(areas.names,' '))),lower(trim(search_text)))>0
    and (trim(practice_text)='' or exists(select 1 from unnest(areas.names) n
      where strpos(lower(n),lower(replace(trim(practice_text),'-',' ')))>0))
    and (trim(location_text)='' or exists(select 1 from unnest(coverage.names) n
      where strpos(lower(n),lower(trim(location_text)))>0)
      or exists(select 1 from public.places town join public.practitioner_service_areas s
        on s.practitioner_id=p.id and s.place_id is null
        and (s.municipality_id=town.municipality_id or (s.municipality_id is null and s.province_id=town.province_id))
        where town.search_name=lower(trim(location_text))))
  order by p.public_name,p.id limit 21 offset greatest(page_offset,0);
$$;
revoke all on function public.search_practitioner_directory(text,text,text,boolean,integer,uuid) from public;
grant execute on function public.search_practitioner_directory(text,text,text,boolean,integer,uuid) to anon, authenticated;
