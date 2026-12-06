import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import { isUuid,currentSouthAfricanDate } from "@/lib/form-data";
import PrintMatterReport from "./print-report";

export default async function MatterReportPage({params}:{params:Promise<{id:string}>}) {
  if(!isSupabaseConfigured)redirect("/jcstudio");
  const {id}=await params;
  if(!isUuid(id))notFound();
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if(!user)redirect("/login");
  const {data:matter,error}=await db.from("practice_matters").select("id,firm_id,matter_number,title,client_name,practice_area,status,opened_on,due_on").eq("id",id).maybeSingle();
  if(error||!matter)notFound();
  const firm=matter.firm_id?await db.from("law_firms").select("legal_name").eq("id",matter.firm_id).maybeSingle():null;
  const {data:tasks,error:taskError}=await db.from("practice_tasks").select("id,title,status,priority,due_at").eq("matter_id",id).order("due_at",{ascending:true,nullsFirst:false}).limit(100);
  const fmt=(date:string)=>new Date(date).toLocaleString("en-ZA",{dateStyle:"medium",timeStyle:"short",timeZone:"Africa/Johannesburg"});
  return <main className="jcstudio-page"><div className="jcs-document-controls"><Link href={`/jcstudio/matters/${id}`}>← Return to matter</Link></div><PrintMatterReport>
    <header><div><p>{firm?.data?.legal_name??"Independent practice"}</p><h1>Matter activity report</h1><p>Internal draft · confidential</p></div><div><p>Reference: {matter.matter_number}</p><p>Prepared: {currentSouthAfricanDate()}</p></div></header>
    <h2>Matter details</h2><table><tbody><tr><th>Client</th><td>{matter.client_name}</td></tr><tr><th>Matter</th><td>{matter.title}</td></tr><tr><th>Practice area</th><td>{matter.practice_area}</td></tr><tr><th>Status</th><td>{matter.status.replaceAll("_"," ")}</td></tr><tr><th>Opened</th><td>{matter.opened_on}</td></tr><tr><th>Target date</th><td>{matter.due_on??"Not set"}</td></tr></tbody></table>
    <h2>Task register (first 100 records)</h2>
    {taskError?<p role="alert">Task data unavailable. Do not rely on this report as complete.</p>:tasks?.length?<table><thead><tr><th>Task</th><th>Status</th><th>Priority</th><th>Deadline (SAST)</th></tr></thead><tbody>{tasks.map(task=><tr key={task.id}><td>{task.title}</td><td>{task.status.replaceAll("_"," ")}</td><td>{task.priority}</td><td>{task.due_at?fmt(task.due_at):"Not set"}</td></tr>)}</tbody></table>:<p>No tasks recorded.</p>}
    <footer className="jcs-document-footer"><p>JCStudio · Internal confidential draft. Review before sharing. Not a legal instrument, signed document, invoice or proof of payment.</p></footer>
  </PrintMatterReport></main>;
}
