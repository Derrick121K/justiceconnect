import {createClient} from "@supabase/supabase-js";
import {randomBytes} from "node:crypto";
import {pilotTotp} from "./pilot-totp.mjs";
import {spawnSync} from "node:child_process";
import {readFileSync,writeFileSync,existsSync} from "node:fs";
const url=process.env.NEXT_PUBLIC_SUPABASE_URL,anon=process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY,secret=process.env.JC_BOARD_LOCAL_SERVICE_ROLE,commit=process.env.JC_BOARD_SOURCE_COMMIT;
if(url!=="http://127.0.0.1:57421"||!anon||!secret||!/^[0-9a-f]{40}$/.test(commit??"")||process.env.NEXT_PUBLIC_JC_BOARD_PILOT!=="true")throw Error("Only the isolated board pilot is allowed.");
if(!readFileSync("supabase/config.toml","utf8").includes('project_id = "justiceconnect-board-pilot"'))throw Error("Wrong database project.");
if(existsSync("Fictional-board-accounts.txt")||existsSync("board-pilot-acceptance.json"))throw Error("Pilot already seeded; refusing overwrite.");
function psql(sql){
 const run=spawnSync("docker",["exec","-i","supabase_db_justiceconnect-board-pilot","psql","-X","-qAt","-v","ON_ERROR_STOP=1","-U","postgres","-d","postgres"],{input:sql,encoding:"utf8",maxBuffer:1024*1024});
 if(run.status!==0)throw Error("Local PostgreSQL operation failed: "+String(run.stderr??"").slice(0,1500));
 return run.stdout.trim();
}
if(psql("select count(*) from auth.users;")!=="0")throw Error("Local stack is not empty. Refusing to seed.");
const opts={auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}};
const admin=createClient(url,secret,opts);
const accounts=[["ownerA","owner-a","Fictional Firm A Owner"],["reviewerA","reviewer-a","Fictional Firm A Reviewer"],["ownerB","owner-b","Fictional Firm B Owner"],["employeeA","employee-a","Fictional Firm A Employee"],["clientA","client-a","Fictional Client A"],["clientB","client-b","Fictional Client B"],["compliance","compliance","Fictional Compliance Reviewer"],["platform","platform","Fictional Platform Administrator"]];
const users={};
for(const [key,alias,name] of accounts){
 const email="jc-board-"+alias+"@example.com",password=randomBytes(24).toString("base64url")+"Aa1!";
 const result=await admin.auth.admin.createUser({email,password,email_confirm:true,user_metadata:{display_name:name}});
 if(result.error||!result.data.user||!(/^[0-9a-f-]{36}$/i.test(result.data.user.id)))throw Error("Local fictional Auth account could not be created: "+key);
 users[key]={id:result.data.user.id,email,password,name};
}
const id=key=>users[key].id;
const A="b0000000-0000-4000-8000-000000000001",B="b0000000-0000-4000-8000-000000000002",PA="b0000000-0000-4000-8000-000000000011",PB="b0000000-0000-4000-8000-000000000012";
const MA="b0000000-0000-4000-8000-000000000021",MB="b0000000-0000-4000-8000-000000000022",LA="b0000000-0000-4000-8000-000000000031",EA="b0000000-0000-4000-8000-000000000041";
const sql=`begin;
update private.trust_pilot_settings set enabled=true where singleton;
insert into public.user_roles(user_id,role) values('${id("platform")}','super_admin'),('${id("compliance")}','compliance_officer');
insert into public.law_firms(id,legal_name,created_by,status,verification_status) values
('${A}','Fictional A Legal Practice','${id("ownerA")}','active','verified'),('${B}','Fictional B Legal Practice','${id("ownerB")}','active','verified');
insert into public.firm_members(firm_id,user_id,firm_role,status) values
('${A}','${id("reviewerA")}','administrator','active'),('${A}','${id("employeeA")}','staff','active')
on conflict(firm_id,user_id) do nothing;
insert into public.practitioners(id,user_id,practitioner_type,public_name,biography,accepts_remote_matters,profile_visibility,verification_status)
values('${PA}','${id("ownerA")}','attorney','Fictional Practitioner A','Fictional demonstration profile. No real professional credentials.',true,true,'verified'),('${PB}','${id("ownerB")}','attorney','Fictional Practitioner B','Fictional demonstration profile. No real professional credentials.',true,true,'verified');
insert into public.practitioner_credentials(practitioner_id,credential_type,issuing_body,verification_status,verified_at,verified_by,expires_at)
values('${PA}','lpc_registration','Fictional pilot fixture','verified',now(),'${id("compliance")}',current_date+365),('${PB}','lpc_registration','Fictional pilot fixture','verified',now(),'${id("compliance")}',current_date+365);
insert into public.practitioner_practice_areas(practitioner_id,practice_area_id) select '${PA}',id from public.practice_areas where is_active order by sort_order limit 1;
insert into public.practitioner_practice_areas(practitioner_id,practice_area_id) select '${PB}',id from public.practice_areas where is_active order by sort_order limit 1;
insert into public.legal_matters(id,client_user_id,title,public_summary,province_id,consultation_mode,urgency,status,matching_consent_at,submitted_at,privacy_notice_version)
select '${LA}','${id("clientA")}','Fictional contract enquiry','A fictional contract enquiry for the board presentation only.',id,'remote','normal','matching',now(),now(),'board-pilot' from public.provinces order by id limit 1;
insert into public.matter_practice_areas(matter_id,practice_area_id) select '${LA}',id from public.practice_areas where is_active order by sort_order limit 1;
insert into public.practice_matters(id,firm_id,client_user_id,client_name,title,practice_area,responsible_user_id,created_by,due_on,priority)
values('${MA}','${A}','${id("clientA")}','Fictional Client A','Fictional contract administration','Commercial','${id("ownerA")}','${id("ownerA")}',current_date+7,'high'),
('${MB}','${B}','${id("clientB")}','Fictional Client B','Fictional estate administration','Estates','${id("ownerB")}','${id("ownerB")}',current_date+14,'normal');
insert into public.practice_matter_members(matter_id,user_id,permission,added_by)
values('${MA}','${id("ownerA")}','manage','${id("ownerA")}'),('${MB}','${id("ownerB")}','manage','${id("ownerB")}') on conflict(matter_id,user_id) do nothing;
insert into public.practice_tasks(matter_id,title,assigned_to,created_by,priority,due_at)
values('${MA}','Review fictional contract instructions','${id("ownerA")}','${id("ownerA")}','high',now()+interval '2 days');
insert into public.practice_events(matter_id,title,event_type,starts_at,ends_at,created_by)
values('${MA}','Fictional client consultation','consultation',now()+interval '1 day',now()+interval '1 day 1 hour','${id("ownerA")}');
insert into public.practice_time_entries(matter_id,user_id,description,duration_minutes,billable,rate_minor)
values('${MA}','${id("ownerA")}','Fictional preparation',45,true,120000);
insert into public.practice_specialist_records(matter_id,kind,title,external_reference,party_name,details,created_by)
values('${MA}','contract','Fictional agreement register','DEMO-001','Fictional parties','Demonstration only. Not an executed agreement.','${id("ownerA")}'),
('${MB}','estate_asset','Fictional estate asset','DEMO-B','Fictional estate','Tenant B only.','${id("ownerB")}');
insert into public.practice_employees(id,firm_id,user_id,employee_number,full_name,position_title,employment_type,started_on,created_by)
values('${EA}','${A}','${id("employeeA")}','DEMO-A01','Fictional Employee A','Practice assistant','permanent',current_date-30,'${id("ownerA")}');
insert into public.practice_payroll_drafts(firm_id,employee_id,period_start,gross_minor,paye_minor,uif_minor,other_minor,notes,created_by)
values('${A}','${EA}',date_trunc('month',current_date)::date,1500000,100000,10000,0,'Fictional manual input, not statutory computation','${id("ownerA")}');
commit;`;
psql(sql);
const clients={},evidence=[];
function assert(condition,label){if(!condition)throw Error("Board pilot acceptance failed: "+label);evidence.push(label);console.log("PASS "+label);}
for(const [key] of accounts){
 const db=createClient(url,anon,opts);
 const {data,error}=await db.auth.signInWithPassword({email:users[key].email,password:users[key].password});
 assert(!error&&data.user?.id===id(key),key+" authenticated via local Auth");clients[key]=db;
 if(["compliance","platform"].includes(key)){
  const requirement=await db.rpc("platform_mfa_required");
  assert(!requirement.error&&requirement.data===true,key+" raw entitlement permits enrollment");
  const privileged=await db.rpc(key==="platform"?"is_super_admin":"has_role",key==="platform"?{}:{required_role:"compliance_officer"});
  assert(!privileged.error&&privileged.data===false,key+" AAL1 blocked at database privilege boundary");
  const enrollment=await db.auth.mfa.enroll({factorType:"totp"});assert(!enrollment.error&&!!enrollment.data,key+" enrolls fictional authenticator");
  const factor=enrollment.data.id;users[key].totp=enrollment.data.totp.secret;
  const challenge=await db.auth.mfa.challenge({factorId:factor});assert(!challenge.error&&!!challenge.data,key+" receives MFA challenge");
  const verify=await db.auth.mfa.verify({factorId:factor,challengeId:challenge.data.id,code:pilotTotp(users[key].totp)});assert(!verify.error,key+" verifies fictional authenticator");
  const elevated=await db.rpc(key==="platform"?"is_super_admin":"has_role",key==="platform"?{}:{required_role:"compliance_officer"});
  assert(!elevated.error&&elevated.data===true,key+" AAL2 privilege confirmed by database");
  const live=await db.rpc("platform_session_verified");assert(!live.error&&live.data===true,key+" live verified session confirmed");
 }
}
async function expectCount(query,count,label){const r=await query;assert(!r.error&&r.data?.length===count,label);}
await expectCount(clients.ownerA.from("practice_matters").select("id").eq("id",MA),1,"Firm A can read its matter");
await expectCount(clients.ownerB.from("practice_matters").select("id").eq("id",MA),0,"Firm B cannot read Firm A matter");
await expectCount(clients.clientA.from("practice_matters").select("id").eq("id",MA),0,"Client cannot read private practice record");
await expectCount(clients.clientA.from("legal_matters").select("id").eq("id",LA),1,"Client can read own marketplace enquiry");
await expectCount(clients.employeeA.from("practice_employees").select("id").eq("id",EA),1,"Employee self-service access");
await expectCount(clients.ownerB.from("practice_employees").select("id").eq("id",EA),0,"Firm B cannot read Firm A HR");
const invoice=await clients.ownerA.rpc("create_practice_invoice_draft",{target_matter:MA,items:[{description:"Fictional legal preparation",quantity:"1.50",unit_minor:120000}],tax_cents:0,target_due:null});
assert(!invoice.error&&typeof invoice.data==="string","Atomic invoice draft created through authenticated API");
const deniedReview=await clients.reviewerA.rpc("review_practice_invoice",{target_invoice:invoice.data,review_decision:"approved",review_note:"Fictional unverified approval"});
assert(deniedReview.error?.code==="42501","AAL1 finance approval denied by database");
const enrolled=await clients.reviewerA.auth.mfa.enroll({factorType:"totp"});assert(!enrolled.error&&!!enrolled.data,"Reviewer enrolls authenticator");
users.reviewerA.totp=enrolled.data.totp.secret;
const reviewerFactor=enrolled.data.id;
const reviewerChallenge=await clients.reviewerA.auth.mfa.challenge({factorId:reviewerFactor});assert(!reviewerChallenge.error&&!!reviewerChallenge.data,"Reviewer receives challenge");
const reviewerVerify=await clients.reviewerA.auth.mfa.verify({factorId:reviewerFactor,challengeId:reviewerChallenge.data.id,code:pilotTotp(users.reviewerA.totp)});assert(!reviewerVerify.error,"Reviewer verifies authenticator");
const sensitive=await clients.reviewerA.rpc("sensitive_session_verified");assert(!sensitive.error&&sensitive.data===true,"Live MFA verified for financial operations");
const review=await clients.reviewerA.rpc("review_practice_invoice",{target_invoice:invoice.data,review_decision:"approved",review_note:"Fictional presentation approval; not a tax invoice."});
assert(!review.error&&typeof review.data==="string","Independent invoice draft review");
const report=await clients.clientA.rpc("submit_compliance_report",{report_category:"service_complaint",report_subject:"Fictional service feedback",report_description:"A fictional service feedback case for demonstration only.",report_urgency:"normal"});
assert(!report.error&&typeof report.data==="string","Client submits compliance report");
const result=await clients.compliance.rpc("review_compliance_report",{target_report:report.data,expected_status:"submitted",next_status:"investigating",internal_note:"Fictional private investigation",external_response:"Fictional report received."});
assert(!result.error&&result.data===report.data,"Compliance reviewer records investigation");
await expectCount(clients.clientA.from("compliance_report_reviews").select("id").eq("report_id",report.data),0,"Reporter cannot read private investigation");
await expectCount(clients.clientA.from("notifications").select("id").eq("category","compliance"),1,"Reporter receives notification");
await expectCount(clients.clientB.from("compliance_reports").select("id").eq("id",report.data),0,"Unrelated client cannot read complaint");
await expectCount(createClient(url,anon,opts).rpc("search_practitioner_directory",{search_text:"Fictional Practitioner"}),2,"Public directory shows fictional practitioners");
const audit=await clients.platform.from("audit_events").select("id").limit(1);
assert(!audit.error&&audit.data?.length>0,"Platform administrator reads audit metadata");
writeFileSync("Fictional-board-accounts.txt",["FICTIONAL LOCAL PRESENTATION ONLY — NEVER USE ON HOSTED SERVICE","App: http://127.0.0.1:57430/board-demo","Commit: "+commit,"",...accounts.flatMap(([key])=>[users[key].name,users[key].email,users[key].password,...(users[key].totp?["Fictional TOTP setup key: "+users[key].totp]:[]),""])].join("\n"),{flag:"wx",mode:0o600});
writeFileSync("board-pilot-acceptance.json",JSON.stringify({sourceCommit:commit,environment:"isolated fictional loopback pilot",checkedAt:new Date().toISOString(),passed:evidence,notVerified:["Windows installer signature","real client production security","statutory payroll","regulated trust accounting","payment provider","electronic signatures","browser workflow acceptance"]},null,2),{flag:"wx",mode:0o600});
console.log("Local Auth/API acceptance passed. Credentials saved locally without printing.");
