import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import {practiceWorkflows} from "@/lib/practice-workflows";
import {addPracticeWorkflow} from "@/app/jcstudio/actions";
import {StagedWorkflows} from "./staged-workflows";

export default async function Workflows({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{error?:string;message?:string}>}){
  if(!isSupabaseConfigured)redirect("/jcstudio");
  const {id}=await params;const query=await searchParams;
  if(!isUuid(id))notFound();
  const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
  const {data:matter,error}=await db.from("practice_matters").select("id,title,matter_number").eq("id",id).maybeSingle();
  if(error||!matter)notFound();
  return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href={`/jcstudio/matters/${id}`}>← Return to matter</Link><div><span className="eyebrow dark">{matter.matter_number}</span><h1>Specialist workflow library</h1><p>{matter.title} · Select and add real tasks to the matter.</p></div></header>
    {query.error&&<p role="alert" className="form-alert">{query.error}</p>}{query.message&&<p className="form-alert success">{query.message}</p>}
    <p className="jcstudio-notice">These are internal work-planning checklists, not legal advice or statutory deadline calculations. A qualified practitioner must review and customise every task. Tasks are assigned to your account. Existing matching titles are skipped; concurrent requests may require manual deduplication.</p>
    <StagedWorkflows matter={id} actor={user.id}/><div className="jcstudio-detail-grid">{Object.entries(practiceWorkflows).map(([key,pack])=><section key={key} className="jcstudio-panel"><h2>{pack.label}</h2><form action={addPracticeWorkflow} className="jcs-checklist"><input type="hidden" name="matter_id" value={id}/><input type="hidden" name="workflow" value={key}/>{pack.tasks.map(title=><label key={title}><input name="task" type="checkbox" value={title} defaultChecked/><span>{title}</span></label>)}<button type="submit" className="btn btn-gold">Add selected tasks</button></form></section>)}</div>
  </main>;
}
