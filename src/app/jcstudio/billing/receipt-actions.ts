"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText} from "@/lib/form-data";
import {businessMinor} from "@/lib/business-ledger";
export async function issueFeeInvoice(form:FormData){
 const id=readFormText(form,"invoice_id");if(!isUuid(id))redirect("/jcstudio/billing");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("issue_practice_fee_invoice",{target_invoice:id});
 redirect("/jcstudio/billing/"+id+(error?"?error=Issuance%20denied":"?saved=1"));
}
export async function proposeReceipt(form:FormData){
 const id=readFormText(form,"invoice_id");if(!isUuid(id))redirect("/jcstudio/billing");
 const url="/jcstudio/billing/"+id,ref=readFormText(form,"reference"),date=readFormText(form,"date"),minor=businessMinor(readFormText(form,"amount"));
 if(ref.length<2||ref.length>100||!isDateOnly(date)||minor===null)redirect(url+"?error=Invalid%20receipt");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("propose_business_receipt",{target_invoice:id,bank_ref:ref,receipt_date:date,receipt_minor:minor});
 redirect(url+(error?"?error=Receipt%20denied":"?saved=1"));
}
export async function reviewReceipt(form:FormData){
 const id=readFormText(form,"invoice_id"),receipt=readFormText(form,"receipt_id"),decision=readFormText(form,"decision"),note=readFormText(form,"note");if(!isUuid(id))redirect("/jcstudio/billing");
 const url="/jcstudio/billing/"+id;
 if(!isUuid(receipt)||!["allocated","rejected"].includes(decision)||note.length<5||note.length>500)redirect(url+"?error=Invalid%20review");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("review_business_receipt",{target_receipt:receipt,review_decision:decision,review_note:note});
 redirect(url+(error?"?error=Allocation%20denied":"?saved=1"));
}
