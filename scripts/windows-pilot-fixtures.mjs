import {createClient} from "@supabase/supabase-js";
import {randomBytes} from "node:crypto";
import {readFile,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {spawnSync} from "node:child_process";

const endpoint="http://127.0.0.1:56421";
const container="supabase_db_jcstudio-windows-pilot";
if(process.env.NEXT_PUBLIC_SUPABASE_URL!==endpoint || !process.env.JCSTUDIO_PILOT_HOME)
  throw new Error("Refusing to seed outside the dedicated JCStudio loopback pilot.");
const check=spawnSync("docker",["inspect","--format","{{.Name}}",container],{encoding:"utf8"});
if(check.status!==0 || check.stdout.trim()!=="/"+container) throw new Error("Dedicated pilot container not found.");
function sql(input){
  const r=spawnSync("docker",["exec","-i",container,"psql","-X","-U","postgres","-d","postgres","-v","ON_ERROR_STOP=1"],{input,encoding:"utf8"});
  if(r.status!==0) throw new Error(r.stderr || "Fictional fixture SQL failed.");
}
const aFirm="ea000000-0000-4000-8000-000000000010";
const bFirm="ea000000-0000-4000-8000-000000000011";
if(process.argv.includes("--revoke")){
  sql(`update private.desktop_entitlements set enabled=false where firm_id='${aFirm}';`);
  console.log("Pilot Firm A revoked in the dedicated local database.");
  process.exit(0);
}

const key=process.env.JCSTUDIO_PILOT_SERVICE_KEY;
if(!key) throw new Error("Missing local Admin API key.");
const db=createClient(endpoint,key,{auth:{autoRefreshToken:false,persistSession:false}});
const credentials=join(process.env.JCSTUDIO_PILOT_HOME,"Fictional-test-accounts.txt");
const people=[{email:"pilot-firm-a@example.com",password:randomBytes(21).toString("base64url")},
              {email:"pilot-firm-b@example.com",password:randomBytes(21).toString("base64url")}];
try{
  const known=(await readFile(credentials,"utf8")).trim().split(/\r?\n/);
  for(const p of people){
    const line=known.find(l=>l.startsWith(p.email+" "));
    if(line && /^[A-Za-z0-9_-]{28}$/.test(line.slice(p.email.length+1)))p.password=line.slice(p.email.length+1);
  }
}catch(e){if(e.code!=="ENOENT")throw e;}
const known=await db.auth.admin.listUsers({perPage:100});
if(known.error) throw new Error("The local Auth Admin API is not ready.");
for(const p of people){
  const previous=known.data.users.find(u=>u.email===p.email);
  const result=previous ? await db.auth.admin.updateUserById(previous.id,{password:p.password,email_confirm:true})
                        : await db.auth.admin.createUser({...p,email_confirm:true});
  const id=result.data.user?.id;
  if(result.error || typeof id!=="string" || !/^[0-9a-f-]{36}$/.test(id)) throw new Error("Could not create a fictional account.");
  p.id=id;
}
const [a,b]=people;
sql(`begin;
update public.profiles set status='active' where id in ('${a.id}','${b.id}');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
 ('${aFirm}','Pilot Firm A','${a.id}','active','verified'),('${bFirm}','Pilot Firm B','${b.id}','active','verified')
 on conflict(id) do nothing;
insert into public.firm_members(firm_id,user_id,firm_role,status) values
 ('${aFirm}','${a.id}','owner','active'),('${bFirm}','${b.id}','owner','active')
 on conflict(firm_id,user_id) do update set status=excluded.status,firm_role=excluded.firm_role;
insert into public.practice_matters(id,firm_id,title,client_name,responsible_user_id,created_by) values
 ('ea000000-0000-4000-8000-000000000020','${aFirm}','Fictional matter A','Fictional client A','${a.id}','${a.id}'),
 ('ea000000-0000-4000-8000-000000000021','${bFirm}','Fictional matter B','Fictional client B','${b.id}','${b.id}')
 on conflict(id) do nothing;
insert into public.practice_events(id,matter_id,title,event_type,starts_at,ends_at,created_by) values
 ('ea000000-0000-4000-8000-000000000030','ea000000-0000-4000-8000-000000000020','Fictional hearing A','court',now()+interval '1 day',now()+interval '25 hours','${a.id}'),
 ('ea000000-0000-4000-8000-000000000031','ea000000-0000-4000-8000-000000000021','Fictional hearing B','court',now()+interval '1 day',now()+interval '25 hours','${b.id}')
 on conflict(id) do update set starts_at=excluded.starts_at,ends_at=excluded.ends_at;
insert into private.desktop_entitlements(firm_id,enabled) values ('${aFirm}',true),('${bFirm}',true)
 on conflict(firm_id) do update set enabled=excluded.enabled;
insert into private.firm_desktop_modules(firm_id,module_key,valid_until) values
 ('${aFirm}','matters',now()+interval '1 day'),('${aFirm}','diary',now()+interval '1 day'),('${bFirm}','matters',now()+interval '1 day')
 on conflict(firm_id,module_key) do update set valid_until=excluded.valid_until;
commit;`);
await writeFile(credentials,people.map(p=>p.email+" "+p.password).join("\n")+"\n",{mode:0o600});
console.log("Fictional two-firm credentials saved locally:",credentials);
