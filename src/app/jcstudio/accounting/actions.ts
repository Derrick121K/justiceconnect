"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText} from "@/lib/form-data";
import {businessAccounts,businessMinor} from "@/lib/business-ledger";
export async function proposeJournal(form:FormData){
 const firm=readFormText(form,"firm_id");if(!isUuid(firm))redirect("/jcstudio/accounting");
 const url="/jcstudio/accounting/"+firm;
 const date=readFormText(form,"date"),ref=readFormText(form,"reference"),description=readFormText(form,"description"),debit=readFormText(form,"debit"),credit=readFormText(form,"credit"),minor=businessMinor(readFormText(form,"amount"));
 if(!isDateOnly(date)||ref.length<2||ref.length>100||description.length<5||description.length>500||debit===credit||!businessAccounts.some(c=>c===debit)||!businessAccounts.some(c=>c===credit)||minor===null)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("propose_business_journal",{target_firm:firm,entry_date:date,entry_ref:ref,entry_description:description,debit_code:debit,credit_code:credit,entry_minor:minor});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
export async function reviewJournal(form:FormData){
 const firm=readFormText(form,"firm_id"),id=readFormText(form,"journal_id"),decision=readFormText(form,"decision"),note=readFormText(form,"note");if(!isUuid(firm))redirect("/jcstudio/accounting");
 const url="/jcstudio/accounting/"+firm;
 if(!isUuid(id)||!["posted","rejected"].includes(decision)||note.length<5||note.length>500)redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("review_business_journal",{target_journal:id,review_decision:decision,review_note:note});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
