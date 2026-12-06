// CI-only logical database recovery rehearsal. Never accepts a remote host or connection string.
import {spawnSync} from "node:child_process";
import {randomBytes} from "node:crypto";
import {readFileSync,writeFileSync} from "node:fs";
if(process.env.CI!=="true"||process.env.NEXT_PUBLIC_JC_BOARD_PILOT!=="true"||process.env.NEXT_PUBLIC_SUPABASE_URL!=="http://127.0.0.1:57421"||!readFileSync("supabase/config.toml","utf8").includes('project_id = "justiceconnect-board-pilot"'))throw Error("Recovery rehearsal restricted to isolated CI.");
const source=process.env.JC_BOARD_SOURCE_COMMIT;
if(!/^[a-f0-9]{40}$/.test(source??"")||JSON.parse(readFileSync("board-pilot-acceptance.json","utf8")).sourceCommit!==source)throw Error("Wrong acceptance source commit.");
const container="supabase_db_justiceconnect-board-pilot";
function run(args,input){const r=spawnSync("docker",["exec",...(input!==undefined?["-i"]:[]),container,...args],{input,encoding:"utf8",maxBuffer:8*1024*1024,timeout:180000});if(r.status!==0){const detail=String(r.stderr??"").split(/\r?\n/).filter(l=>/^(pg_restore|pg_dump|createdb|dropdb|ERROR|psql):.*(?:error|ERROR|fatal|FATAL)/i.test(l)).slice(0,4).map(l=>l.replace(/(?:password|secret|token|authorization|bearer)\s*[:=]\s*\S+/gi,"[redacted]").slice(0,400)).join(" | ");throw Error("Local recovery command failed: "+args[0]+" (exit "+r.status+")"+(detail?" — "+detail:""));}return r.stdout.trim();}
function query(db,sql){return run(["psql","-X","-qAt","-v","ON_ERROR_STOP=1","-U","postgres","-d",db],sql);}
if(query("postgres","select count(*)=8 and bool_and(email like 'jc-board-%@example.com') from auth.users;")!=="t")throw Error("Refusing to copy non-fictional accounts.");
const suffix=randomBytes(8).toString("hex"),target="jc_recovery_"+suffix,dump="/tmp/"+target+".dump";
const tables=["auth.users","public.law_firms","public.firm_members","public.practice_matters","public.practice_invoices","public.practice_invoice_reviews","public.practice_business_journals","public.practice_bank_period_closures","public.practice_trust_entries","public.practice_issued_payslips","public.practice_workflow_stages","public.practice_document_versions","public.practice_document_generation","public.compliance_reports","public.compliance_report_reviews","public.audit_events","storage.buckets","storage.objects"];
const fingerprint=tables.map(t=>"select count(*)::text || ':' || coalesce(md5(string_agg(to_jsonb(t)::text,',' order by to_jsonb(t)::text)),'empty') from "+t+" t;").join("\n");
const start=Date.now();let created=false;
try{
 const expected=query("postgres",fingerprint);
 run(["sh","-c",'umask 077; exec pg_dump -U postgres --no-password --format=custom --no-publications --no-subscriptions --file="$1" postgres',"sh",dump]);
 run(["createdb","-U","postgres","-T","template0",target]);created=true;
 // Supabase-managed objects have owners that postgres cannot SET ROLE to.
 // Restore without owner reassignment; retain ACLs and verify the restored security boundary.
 run(["pg_restore","-U","postgres","--exit-on-error","--no-owner","--no-publications","--no-subscriptions","-d",target,dump]);
 if(query(target,fingerprint)!==expected)throw Error("Restored business records differ from source.");
 const owner=query(target,"select id from auth.users where email='jc-board-owner-a@example.com';");
 const outsider=query(target,"select id from auth.users where email='jc-board-owner-b@example.com';");
 if(![owner,outsider].every(x=>/^[0-9a-f-]{36}$/.test(x)))throw Error("Restored fixture users missing.");
 const matter="b0000000-0000-4000-8000-000000000021";
 function visible(actor){return query(target,"begin; set local role authenticated; set local request.jwt.claim.sub = '"+actor+"'; select count(*) from public.practice_matters where id='"+matter+"'; rollback;");}
 if(visible(owner)!=="1"||visible(outsider)!=="0")throw Error("Restored tenant access boundary failed.");
 const guards=query(target,"select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal and t.tgname='require_sensitive_mfa' and c.relnamespace='public'::regnamespace;");
 if(guards!=="13")throw Error("Restored sensitive approval guards missing.");
 writeFileSync("board-recovery-acceptance.json",JSON.stringify({sourceCommit:source,environment:"fictional local PostgreSQL only",checkedAt:new Date().toISOString(),elapsedSeconds:Math.round((Date.now()-start)/1000),passed:["Logical archive restored into separate empty database","Selected business, identity and storage metadata match source","Restored matter tenant separation","13 sensitive MFA triggers restored"],notVerified:["Hosted backup execution","Actual Storage object bytes","Off-site encryption and retention","Hosted disaster recovery","Production RTO/RPO","Original managed object ownership (restore uses --no-owner)"]},null,2),{flag:"wx",mode:0o600});
 console.log("PASS isolated logical recovery rehearsal");
}finally{
 try{if(created)run(["dropdb","-U","postgres",target]);}finally{run(["rm","-f",dump]);}
}
