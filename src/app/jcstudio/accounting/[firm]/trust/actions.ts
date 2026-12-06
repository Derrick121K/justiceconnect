"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText} from "@/lib/form-data";
import {businessMinor} from "@/lib/business-ledger";
function target(form:FormData){const firm=readFormText(form,"firm_id");if(!isUuid(firm))redirect("/jcstudio/accounting");return {firm,url:"/jcstudio/accounting/"+firm+"/trust"};}
export async function proposeTrust(form:FormData){
 const {url}=target(form),matter=readFormText(form,"matter_id"),kind=readFormText(form,"kind"),date=readFormText(form,"date"),ref=readFormText(form,"reference"),investment=readFormText(form,"investment"),instruction=readFormText(form,"instruction"),minor=businessMinor(readFormText(form,"amount"));
 if(!isUuid(matter)||!isDateOnly(date)||!["receipt","disbursement","investment_86_4","redemption_86_4"].includes(kind)||minor===null||ref.length<2||ref.length>100)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("propose_trust_entry",{target_matter:matter,entry_kind:kind,evidence_date:date,bank_ref:ref,investment_ref:investment||null,instruction_ref:instruction||null,entry_minor:minor});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
export async function reviewTrust(form:FormData){
 const {url}=target(form),id=readFormText(form,"entry_id"),decision=readFormText(form,"decision"),note=readFormText(form,"note");
 if(!isUuid(id)||!["posted","rejected"].includes(decision)||note.length<5||note.length>500)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("review_trust_entry",{target_entry:id,review_decision:decision,review_note:note});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
export async function compareBank(form:FormData){
 const {firm,url}=target(form),kind=readFormText(form,"account"),date=readFormText(form,"date"),ref=readFormText(form,"reference"),raw=readFormText(form,"amount");
 const neg=raw.startsWith("-"),unsigned=neg?raw.slice(1):raw,minor=/^0(?:\.0{1,2})?$/.test(unsigned)?0:businessMinor(unsigned);
 if(!isDateOnly(date)||!["business_bank","trust_bank","trust_investment_principal"].includes(kind)||ref.length<2||ref.length>160||minor===null)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("record_bank_comparison",{target_firm:firm,account_code:kind,statement_date:date,statement_ref:ref,statement_cents:neg?-minor:minor});
 redirect(url+(error?"?error=denied":"?saved=1"));
}

export async function recordInterest(form:FormData){
 const {firm,url}=target(form),section=readFormText(form,"section"),investment=readFormText(form,"investment_id"),date=readFormText(form,"date"),ref=readFormText(form,"reference"),gross=businessMinor(readFormText(form,"gross"));
 if(!["86_2","86_3","86_4"].includes(section)||!isDateOnly(date)||ref.length<2||ref.length>160||gross===null||(section==="86_4"?!isUuid(investment):!!investment))redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("record_trust_interest",{target_firm:firm,section_name:section,target_investment:investment||null,interest_date:date,bank_reference:ref,gross_cents:gross});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
export async function verifyInterest(form:FormData){
 const {url}=target(form),id=readFormText(form,"interest_id"),decision=readFormText(form,"decision"),note=readFormText(form,"note");
 if(!isUuid(id)||!["verified","rejected"].includes(decision)||note.length<5||note.length>500)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("review_trust_interest",{target_interest:id,review_decision:decision,evidence_note:note});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
export async function recordCoverage(form:FormData){
 const {firm,url}=target(form),date=readFormText(form,"date"),note=readFormText(form,"note");
 const parse=(value:string)=>/^0(?:\.0{1,2})?$/.test(value)?0:businessMinor(value);
 const bank=parse(readFormText(form,"bank")),investment=parse(readFormText(form,"invested"));
 if(!isDateOnly(date)||note.length<5||note.length>500||bank===null||investment===null)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("record_trust_coverage",{target_firm:firm,check_date:date,evidence_note:note,bank_cents:bank,investment_cents:investment});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
