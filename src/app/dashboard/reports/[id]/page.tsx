import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import {reportCategoryLabel} from "@/lib/compliance-reports";
export default async function ReportDetail({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{submitted?:string}>}){
 if(!isSupabaseConfigured)redirect("/login");const {id}=await params;const q=await searchParams;if(!isUuid(id))notFound();
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:report,error}=await db.from("compliance_reports").select("id,category,subject,description,status,urgency,public_response,created_at,updated_at").eq("reporter_id",user.id).eq("id",id).maybeSingle();if(error||!report)notFound();
 return <main className="workspace-page"><div className="wrap workspace-content"><Link className="text-link" href="/dashboard/reports">← My reports</Link><h1>{report.subject}</h1><p>{reportCategoryLabel(report.category)} · {report.urgency} urgency · {report.status}</p>{q.submitted&&<p className="form-alert success">Your report was submitted.</p>}<div className="dash-card"><h2>Report reference</h2><p>{report.id}</p><small>Submitted {new Date(report.created_at).toLocaleString("en-ZA",{timeZone:"Africa/Johannesburg"})}</small><h2>Your report</h2><p className="jcs-preserve">{report.description}</p></div><div className="dash-card"><h2>Latest compliance response</h2><p className="jcs-preserve">{report.public_response||"No review response has been recorded yet."}</p><small>Updated {new Date(report.updated_at).toLocaleString("en-ZA",{timeZone:"Africa/Johannesburg"})}</small></div></div></main>;
}
