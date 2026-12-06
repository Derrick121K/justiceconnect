"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText} from "@/lib/form-data";
import {businessMinor} from "@/lib/business-ledger";
export async function recordLine(form:FormData){
 const firm=readFormText(form,"firm_id");if(!isUuid(firm))redirect("/jcstudio/accounting");
 const url="/jcstudio/accounting/"+firm+"/reconciliation",kind=readFormText(form,"kind"),date=readFormText(form,"date"),ref=readFormText(form,"reference"),raw=readFormText(form,"amount"),negative=raw.startsWith("-"),minor=businessMinor(negative?raw.slice(1):raw);
 if(!["business_bank","trust_bank"].includes(kind)||!isDateOnly(date)||ref.length<2||ref.length>160||minor===null)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("record_bank_line",{target_firm:firm,account_code:kind,line_date:date,line_ref:ref,line_minor:negative?-minor:minor});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
export async function matchLine(form:FormData){
 const firm=readFormText(form,"firm_id");if(!isUuid(firm))redirect("/jcstudio/accounting");
 const url="/jcstudio/accounting/"+firm+"/reconciliation",line=readFormText(form,"line_id"),entry=readFormText(form,"entry_id"),note=readFormText(form,"note");
 if(!isUuid(line)||!isUuid(entry)||note.length<5||note.length>500)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("match_bank_line",{target_line:line,target_entry:entry,review_note:note});
 redirect(url+(error?"?error=denied":"?saved=1"));
}

export async function closePeriod(form:FormData){
 const firm=readFormText(form,"firm_id");if(!isUuid(firm))redirect("/jcstudio/accounting");
 const url="/jcstudio/accounting/"+firm+"/reconciliation",comparison=readFormText(form,"comparison_id"),note=readFormText(form,"note");
 if(!isUuid(comparison)||note.length<5||note.length>500||form.get("confirmed")!=="yes")redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("close_bank_period",{target_comparison:comparison,review_note:note});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
