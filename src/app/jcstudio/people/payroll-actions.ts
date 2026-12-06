"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText} from "@/lib/form-data";
import {parseRand} from "@/lib/billing-preview";
export async function processPayroll(form:FormData){
 const firm=readFormText(form,"firm_id"),draft=readFormText(form,"draft_id"),mode=readFormText(form,"mode");
 if(!isUuid(firm))redirect("/jcstudio/people");
 const url="/jcstudio/people/"+firm;
 if(!isUuid(draft))redirect(url+"?error=Invalid%20payroll%20record");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 if(mode==="review"){
  const decision=readFormText(form,"decision"),note=readFormText(form,"note");
  if(!["approved","rejected"].includes(decision)||note.length<5||note.length>500)redirect(url+"?error=Invalid%20review");
  const {error}=await db.rpc("review_payroll_draft",{target_draft:draft,review_decision:decision,review_note:note});
  redirect(url+(error?"?error=Payroll%20review%20denied":"?saved=1"));
 }
 if(mode==="issue"){
  const paid=readFormText(form,"paid_on"),ref=readFormText(form,"reference"),actual=parseRand(readFormText(form,"actual")),address=readFormText(form,"address"),details=readFormText(form,"deductions");
  if(!isDateOnly(paid)||ref.length<2||ref.length>160||actual===null||address.length<5||address.length>500||details.length>500||form.get("confirmed")!=="yes")redirect(url+"?error=Invalid%20payment%20evidence");
  const {error}=await db.rpc("issue_payroll_payslip",{target_draft:draft,paid_date:paid,payment_ref:ref,actual_cents:actual,employer_location:address,deduction_details:details,regular_salary_confirmed:true});
  redirect(url+(error?"?error=Payslip%20issuance%20denied":"?saved=1"));
 }
 redirect(url+"?error=Invalid%20payroll%20operation");
}
