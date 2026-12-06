"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,readFormText,SAFE_ACTION_ERROR} from "@/lib/form-data";
import {isReportCategory,reportUrgencies,allowedReportTransitions} from "@/lib/compliance-reports";
export async function submitReport(form:FormData){
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const category=readFormText(form,"category"),subject=readFormText(form,"subject"),description=readFormText(form,"description"),urgency=readFormText(form,"urgency");
 if(!isReportCategory(category)||!reportUrgencies.some(x=>x===urgency)||subject.length<5||subject.length>160||description.length<20||description.length>4000)redirect("/dashboard/reports?error=Check%20your%20report%20details");
 const {data,error}=await db.rpc("submit_compliance_report",{report_category:category,report_subject:subject,report_description:description,report_urgency:urgency});
 if(error||typeof data!=="string"||!isUuid(data))redirect("/dashboard/reports?error="+encodeURIComponent("Unable to submit the report. Check your access and daily report limit."));
 redirect(`/dashboard/reports/${data}?submitted=1`);
}
export async function reviewReport(form:FormData){
 const id=readFormText(form,"report_id");if(!isUuid(id))redirect("/admin/reports");const destination=`/admin/reports/${id}`;
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const current=readFormText(form,"expected_status"),next=readFormText(form,"next_status"),note=readFormText(form,"internal_note"),response=readFormText(form,"external_response");
 if(!allowedReportTransitions(current).includes(next)||note.length<10||note.length>4000||response.length<5||response.length>2000)redirect(destination+"?error=Check%20review%20details");
 const {data,error}=await db.rpc("review_compliance_report",{target_report:id,expected_status:current,next_status:next,internal_note:note,external_response:response});
 if(error||data!==id)redirect(destination+"?error="+encodeURIComponent(SAFE_ACTION_ERROR+" Refresh the case to check its current status."));
 redirect(destination+"?saved=1");
}
