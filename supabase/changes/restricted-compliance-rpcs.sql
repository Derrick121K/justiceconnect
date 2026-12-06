begin;
-- Preserve the public RPC contracts while moving privileged implementation bodies
-- into the non-exposed private schema. Existing authorization checks remain intact.
alter function public.search_practitioner_directory(text,text,text,boolean,integer,uuid) set schema private;
create function public.search_practitioner_directory(
 search_text text default '',location_text text default '',practice_text text default '',
 remote_only boolean default false,page_offset integer default 0,profile_id uuid default null
) returns table(id uuid,public_name text,practitioner_type text,biography text,years_experience integer,
 accepts_remote_matters boolean,practice_names text[],location_names text[])
 language sql stable security invoker set search_path='' as $$
 select * from private.search_practitioner_directory(search_text,location_text,practice_text,remote_only,page_offset,profile_id)
$$;
revoke all on function private.search_practitioner_directory(text,text,text,boolean,integer,uuid),public.search_practitioner_directory(text,text,text,boolean,integer,uuid) from public,anon,authenticated;
grant execute on function private.search_practitioner_directory(text,text,text,boolean,integer,uuid),public.search_practitioner_directory(text,text,text,boolean,integer,uuid) to anon,authenticated;
alter function public.review_practitioner(uuid,text) set schema private;
alter function public.review_law_firm(uuid,text) set schema private;
alter function public.review_practitioner_credential(uuid,text,date) set schema private;
create function public.review_practitioner(target_practitioner uuid,decision text)
returns void language sql security invoker set search_path='' as $$select private.review_practitioner(target_practitioner,decision)$$;
create function public.review_law_firm(target_firm uuid,decision text)
returns void language sql security invoker set search_path='' as $$select private.review_law_firm(target_firm,decision)$$;
create function public.review_practitioner_credential(target_credential uuid,decision text,expiry date default null)
returns void language sql security invoker set search_path='' as $$select private.review_practitioner_credential(target_credential,decision,expiry)$$;
revoke all on function private.review_practitioner(uuid,text),private.review_law_firm(uuid,text),private.review_practitioner_credential(uuid,text,date),public.review_practitioner(uuid,text),public.review_law_firm(uuid,text),public.review_practitioner_credential(uuid,text,date) from public,anon,authenticated;
grant execute on function private.review_practitioner(uuid,text),private.review_law_firm(uuid,text),private.review_practitioner_credential(uuid,text,date),public.review_practitioner(uuid,text),public.review_law_firm(uuid,text),public.review_practitioner_credential(uuid,text,date) to authenticated;
commit;
