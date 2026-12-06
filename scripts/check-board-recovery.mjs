// CI-only logical database recovery rehearsal. Never accepts a remote host or connection string.
import {spawn,spawnSync} from "node:child_process";
import {randomBytes} from "node:crypto";
import {readFileSync,writeFileSync} from "node:fs";
if(process.env.CI!=="true"||process.env.NEXT_PUBLIC_JC_BOARD_PILOT!=="true"||process.env.NEXT_PUBLIC_SUPABASE_URL!=="http://127.0.0.1:57421"||!readFileSync("supabase/config.toml","utf8").includes('project_id = "justiceconnect-board-pilot"'))throw Error("Recovery rehearsal restricted to isolated CI.");
const source=process.env.JC_BOARD_SOURCE_COMMIT;
if(!/^[a-f0-9]{40}$/.test(source??"")||JSON.parse(readFileSync("board-pilot-acceptance.json","utf8")).sourceCommit!==source)throw Error("Wrong acceptance source commit.");
const container="supabase_db_justiceconnect-board-pilot";
function run(args,input,asPostgres=false){const r=spawnSync("docker",["exec",...(asPostgres?["--user","postgres"]:[]),...(input!==undefined?["-i"]:[]),container,...args],{input,encoding:"utf8",maxBuffer:8*1024*1024,timeout:180000});if(r.status!==0){const detail=String(r.stderr??"").split(/\r?\n/).filter(l=>/(?:^|\/)(?:pg_restore|pg_dump|createdb|dropdb|psql):.*(?:error|ERROR|fatal|FATAL)|^ERROR:|^FATAL:/i.test(l)).slice(0,4).map(l=>l.replace(/(?:password|secret|token|authorization|bearer)\s*[:=]\s*\S+/gi,"[redacted]").slice(0,400)).join(" | ");throw Error("Local recovery command failed: "+args[0]+" (exit "+r.status+")"+(detail?" — "+detail:""));}return r.stdout.trim();}
function query(db,sql){return run(["psql","-X","-qAt","-v","ON_ERROR_STOP=1","-U","postgres","-d",db],sql);}
if(query("postgres","select count(*)=8 and bool_and(email like 'jc-board-%@example.com') from auth.users;")!=="t")throw Error("Refusing to copy non-fictional accounts.");
// Fresh PostgreSQL cluster in the same disposable CI container, not a new
// database in the managed source cluster. No source role/password changes.
const suffix=randomBytes(8).toString("hex");
const work="/tmp/jc-recovery-"+suffix, data=work+"/data", socket=work+"/socket", dump=work+"/archive.dump", port="55432";
const bin=run(["pg_config","--bindir"],undefined,true);
if(!/^\/[a-zA-Z0-9/_\-.]+$/.test(bin))throw Error("Invalid local PostgreSQL binary directory");
function local(args,input){return run(args,input,true);}
const conn=["-h",socket,"-p",port,"-U","postgres","-d","postgres"];
function restored(sql){return local([bin+"/psql","-X","-qAt","-v","ON_ERROR_STOP=1",...conn],sql);}
const tables=["auth.users","public.law_firms","public.firm_members","public.practice_matters","public.practice_invoices","public.practice_invoice_reviews","public.practice_business_journals","public.practice_bank_period_closures","public.practice_trust_entries","public.practice_issued_payslips","public.practice_workflow_stages","public.practice_document_versions","public.practice_document_generation","public.compliance_reports","public.compliance_report_reviews","public.audit_events","storage.buckets","storage.objects"];
const fingerprint="set timezone='UTC'; set datestyle='ISO, YMD'; set intervalstyle='postgres'; set extra_float_digits=3; set bytea_output='hex';\n"+tables.map(t=>"select '"+t+"' || ':' || count(*)::text || ':' || coalesce(md5(string_agg(to_jsonb(t)::text,',' order by to_jsonb(t)::text collate \"C\")),'empty') from "+t+" t;").join("\n");
// Keep the exporting transaction open through pg_dump; both comparisons and
// the backup use the same immutable MVCC snapshot, including the audit trail.
function exportSnapshot(){
 return new Promise((resolve,reject)=>{
  const child=spawn("docker",["exec","-i",container,"psql","-X","-qAt","-v","ON_ERROR_STOP=1","-U","postgres","-d","postgres"],{stdio:["pipe","pipe","pipe"]});
  let output="", settled=false;
  const timer=setTimeout(()=>{if(!settled){settled=true;child.stdin.end();child.kill();reject(Error("Snapshot export timed out"));}},15000);
  child.stderr.resume();
  child.on("error",()=>{if(!settled){settled=true;clearTimeout(timer);reject(Error("Snapshot exporter unavailable"));}});
  child.on("exit",()=>{if(!settled){settled=true;clearTimeout(timer);reject(Error("Snapshot exporter exited"));}});
  child.stdout.on("data",chunk=>{
   if(settled)return;
   output+=chunk.toString();
   const id=output.split(/\r?\n/).find(line=>/^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{8}-[0-9]+$/.test(line));
   if(id){settled=true;clearTimeout(timer);resolve({id,child});}
  });
  child.stdin.on("error",()=>{if(!settled){settled=true;clearTimeout(timer);reject(Error("Snapshot exporter input failed"));}});
  child.stdin.write("begin isolation level repeatable read read only;\nselect pg_export_snapshot();\n");
 });
}
const start=Date.now();let created=false,started=false,snapshot;

try{
 snapshot=await exportSnapshot();
 const snapshotQuery=sql=>query("postgres","begin isolation level repeatable read read only; set transaction snapshot '"+snapshot.id+"';\n"+sql+"\nrollback;");
 const expected=snapshotQuery(fingerprint);
 const ownershipQuery="select n.nspname||'.'||c.relname||':'||pg_get_userbyid(c.relowner) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('auth','public','private','storage') and c.relkind in ('r','p','v','m','S') order by n.nspname,c.relname;";
 const expectedOwnership=snapshotQuery(ownershipQuery);
 const securityQuery="select n.nspname||'.'||c.relname||':'||c.relrowsecurity::text||':'||c.relforcerowsecurity::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','private','auth','storage') and c.relkind in ('r','p') order by n.nspname,c.relname;";
 const expectedSecurity=snapshotQuery(securityQuery);
 const policyQuery="select schemaname||'.'||tablename||':'||policyname||':'||permissive||':'||roles::text||':'||cmd||':'||coalesce(qual,'')||':'||coalesce(with_check,'') from pg_policies where schemaname in ('public','private','auth','storage') order by schemaname,tablename,policyname;";
 const expectedPolicies=snapshotQuery(policyQuery);
 // GraphQL is a provider-managed service, not used by the REST-based app.
 // Exclude only its schemas and extension TOC entries; retain auth/storage,
 // app schemas, their security objects and all other archive entries.
 // Reconstruct authorization roles from pg_roles without passwords, login
 // credentials or provider-specific per-role GUCs. Preserve privileges and
 // memberships in the independent socket-only cluster.
 const roleDefinitions=query("postgres",`select format(
 'CREATE ROLE %I %s %s %s %s %s %s %s CONNECTION LIMIT %s;',
 rolname,
 case when rolsuper then 'SUPERUSER' else 'NOSUPERUSER' end,
 case when rolinherit then 'INHERIT' else 'NOINHERIT' end,
 case when rolcreaterole then 'CREATEROLE' else 'NOCREATEROLE' end,
 case when rolcreatedb then 'CREATEDB' else 'NOCREATEDB' end,
 case when rolcanlogin then 'LOGIN' else 'NOLOGIN' end,
 case when rolreplication then 'REPLICATION' else 'NOREPLICATION' end,
 case when rolbypassrls then 'BYPASSRLS' else 'NOBYPASSRLS' end,rolconnlimit)
 from pg_roles where rolname<>'postgres' and left(rolname,3)<>'pg_' order by rolname;`);
 const serverVersion=Number(query("postgres","show server_version_num;"));
 if(!Number.isInteger(serverVersion)||serverVersion<160000)throw Error("Expected PostgreSQL 16+ membership options");
 const memberships=query("postgres",`select format('GRANT %I TO %I WITH ADMIN %s, INHERIT %s, SET %s;', parent.rolname,child.rolname,
 case when bool_or(m.admin_option) then 'TRUE' else 'FALSE' end,
 case when bool_or(m.inherit_option) then 'TRUE' else 'FALSE' end,
 case when bool_or(m.set_option) then 'TRUE' else 'FALSE' end)
 from pg_auth_members m join pg_roles parent on parent.oid=m.roleid join pg_roles child on child.oid=m.member
 where left(child.rolname,3)<>'pg_' group by parent.rolname,child.rolname order by parent.rolname,child.rolname;`);
 const preloads=query("postgres","show shared_preload_libraries;");
 if(!/^[a-zA-Z0-9_, .-]*$/.test(preloads))throw Error("Unexpected preload configuration; independent restore refused.");
 local(["mkdir","-m","700",work]);created=true;
 local(["mkdir","-m","700",socket]);
 run(["sh","-c",'umask 077; exec pg_dump -U postgres --no-password --format=custom --no-publications --no-subscriptions --exclude-schema=graphql --exclude-schema=graphql_public --snapshot="$2" --file="$1" postgres',"sh",dump,snapshot.id]);
 snapshot.child.stdin.end("rollback;\n");
 snapshot=null;
 run(["chown","postgres:postgres",dump]);
 local([bin+"/initdb","-D",data,"-U","postgres","--auth-local=peer","--auth-host=reject","--no-instructions"]);
 const options="-c listen_addresses='' -c unix_socket_directories="+socket+" -p "+port+" -c shared_preload_libraries='"+preloads+"'";
 local([bin+"/pg_ctl","-D",data,"-l",work+"/server.log","-o",options,"-w","start"]);started=true;
 if(restored("select current_user='postgres' and rolsuper from pg_roles where rolname=current_user;")!=="t")throw Error("Independent recovery administrator not verified.");
 console.log("Recovery: independent cluster started");
 if(roleDefinitions)restored(roleDefinitions);
 console.log("Recovery: authorization roles reconstructed");
 if(memberships)restored(memberships);
 console.log("Recovery: role memberships reconstructed");
 const toc=local([bin+"/pg_restore","--list",dump]);
 const entries=toc.split(/\r?\n/);
 // pg_dump's schema exclusion may leave default ACLs, schema ACLs and
 // extension-management event triggers referencing provider GraphQL objects.
 // Exclude those named provider artifacts only. No application tables,
 // functions, policies or row triggers are skipped.
 const providerHooks=query("postgres",`select e.evtname
 from pg_event_trigger e join pg_proc p on p.oid=e.evtfoid
 join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='extensions' and
 (p.proname in ('grant_pg_graphql_access','set_graphql_placeholder') or p.prosrc ilike '%graphql_public%')
 order by e.evtname;`).split(/\r?\n/).filter(Boolean);
 if(providerHooks.some(name=>!/^[a-zA-Z0-9_]+$/.test(name)))throw Error("Unexpected provider GraphQL hook name");
 const excluded=entries.filter(line=>{
  if(!/^\d+;/.test(line))return false;
  const entry=line.replace(/^\d+;\s+\d+\s+\d+\s+/,"");
  if(/^(?:EXTENSION - pg_graphql|COMMENT - EXTENSION pg_graphql)(?:\s|$)/.test(entry))return true;
  if(/^(?:ACL|DEFAULT ACL|COMMENT|SECURITY LABEL)\s/.test(entry)&&/(?:^|\s)(?:graphql_public|graphql)(?:\s|$)/.test(entry))return true;
  if(/^EVENT TRIGGER - /.test(entry)&&providerHooks.includes(entry.split(/\s+/)[3]))return true;
  return false;
 });
 console.log("Recovery: excluded "+excluded.length+" provider GraphQL archive entries");
 const restoreList=entries.map(line=>excluded.includes(line)?"; "+line:line).join("\n")+"\n";
 // PostgreSQL can omit CREATE SCHEMA public because initdb supplies it.
 // Verify actual table and table-data entries, rather than a schema TOC entry.
 for(const table of tables){
  const [schema,name]=table.split(".");
  for(const kind of ["TABLE","TABLE DATA"]){
   if(!entries.some(line=>line.includes(" "+kind+" "+schema+" "+name+" ")))throw Error("Archive is missing "+kind+" "+table);
  }
 }
 local(["sh","-c",'umask 077; cat > "$1"',"sh",work+"/restore.list"],restoreList);
 local([bin+"/pg_restore","--no-password","--exit-on-error","--single-transaction","--no-publications","--no-subscriptions","--use-list",work+"/restore.list",...conn,dump]);
 console.log("Recovery: archive restored");
 // PostGIS extension installation in the new cluster uses the restore
 // administrator. Its extension-owned relations must match the source
 // owner before the full catalog comparison. Never rewrite app ownership.
 const postgisMembers="select c.relname||':'||c.relkind::text||':'||pg_get_userbyid(c.relowner) from pg_depend d join pg_extension e on e.oid=d.refobjid join pg_class c on c.oid=d.objid join pg_namespace n on n.oid=c.relnamespace where d.classid='pg_class'::regclass and d.refclassid='pg_extension'::regclass and d.deptype='e' and e.extname='postgis' and n.nspname='public' and c.relname in ('geography_columns','geometry_columns','spatial_ref_sys') order by c.relname;";
 const sourceMembers=query("postgres",postgisMembers).split("\n");
 const targetMembers=restored(postgisMembers).split("\n");
 if(sourceMembers.length!==3||targetMembers.length!==3)throw Error("Expected three PostGIS extension-owned relations");
 for(let i=0;i<sourceMembers.length;i++){
  const [name,kind,owner]=sourceMembers[i].split(":");
  const [targetName,targetKind,targetOwner]=targetMembers[i].split(":");
  if(!["geography_columns","geometry_columns","spatial_ref_sys"].includes(name)||name!==targetName||kind!==targetKind||!["v","r"].includes(kind)||!["postgres","supabase_admin"].includes(owner)||!["postgres","supabase_admin"].includes(targetOwner))throw Error("Unexpected PostGIS ownership metadata");
  if(owner!==targetOwner)restored("alter "+(kind==="v"?"view":"table")+" public."+name+" owner to "+owner+";");
 }
 console.log("Recovery: PostGIS relation ownership reconciled");
 const actual=restored(fingerprint);
 if(actual!==expected){
  const sourceRows=expected.split("\n"), restoredRows=actual.split("\n");
  const mismatches=tables.filter((_,i)=>sourceRows[i]!==restoredRows[i]);
  throw Error("Restored business records differ from source: "+mismatches.map(t=>{const i=tables.indexOf(t);return t+" (source count "+sourceRows[i]?.split(":")[1]+", restored count "+restoredRows[i]?.split(":")[1]+")";}).join(", "));
 }
 function compareCatalog(label,expectedValue,actualValue){
 const expectedLines=new Set(expectedValue.split("\n").filter(Boolean));
 const actualLines=new Set(actualValue.split("\n").filter(Boolean));
 const missing=[...expectedLines].filter(line=>!actualLines.has(line));
 const unexpected=[...actualLines].filter(line=>!expectedLines.has(line));
 if(missing.length||unexpected.length){
  // Catalog diagnostics contain only fictional schema metadata, never row data.
  // Limit policy diagnostics to object identifiers, not predicate contents.
  const safe=line=>line.split(":").slice(0,label==="ownership"?2:3).join(":").slice(0,180);
  throw Error("Restored "+label+" differs: missing "+missing.length+" ["+missing.slice(0,15).map(safe).join(", ")+"]; unexpected "+unexpected.length+" ["+unexpected.slice(0,15).map(safe).join(", ")+"]");
 }
}
 compareCatalog("ownership",expectedOwnership,restored(ownershipQuery));
 compareCatalog("RLS flags",expectedSecurity,restored(securityQuery));
 compareCatalog("policies",expectedPolicies,restored(policyQuery));
 const owner=restored("select id from auth.users where email='jc-board-owner-a@example.com';");
 const outsider=restored("select id from auth.users where email='jc-board-owner-b@example.com';");
 if(![owner,outsider].every(x=>/^[0-9a-f-]{36}$/.test(x)))throw Error("Restored fixture users missing.");
 const matter="b0000000-0000-4000-8000-000000000021";
 function visible(actor){return restored("begin; set local role authenticated; set local request.jwt.claim.sub = '"+actor+"'; select count(*) from public.practice_matters where id='"+matter+"'; rollback;");}
 if(visible(owner)!=="1"||visible(outsider)!=="0")throw Error("Restored tenant access boundary failed.");
 const guards=restored("select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal and t.tgname='require_sensitive_mfa' and c.relnamespace='public'::regnamespace;");
 if(guards!=="13")throw Error("Restored sensitive approval guards missing.");
 writeFileSync("board-recovery-acceptance.json",JSON.stringify({sourceCommit:source,environment:"fictional independent socket-only PostgreSQL recovery cluster",checkedAt:new Date().toISOString(),elapsedSeconds:Math.round((Date.now()-start)/1000),passed:["Logical archive restored into newly initialized independent cluster","Selected business, identity and storage metadata match source","Restored matter tenant separation","13 sensitive MFA triggers restored","Application relation owners match source","All core-schema RLS flags and policy definitions match source"],notVerified:["Hosted backup execution","Actual Storage object bytes","Off-site encryption and retention","Hosted disaster recovery","Production RTO/RPO","Source cluster role passwords, role-specific settings, original role grantors and service configuration","Provider GraphQL schemas and extension"]},null,2),{flag:"wx",mode:0o600});
 console.log("PASS isolated logical recovery rehearsal");
}finally{
 if(snapshot)snapshot.child.stdin.end("rollback;\n");
 try{if(started)local([bin+"/pg_ctl","-D",data,"-m","fast","-w","stop"]);}finally{if(created)local(["rm","-rf",work]);}
}
