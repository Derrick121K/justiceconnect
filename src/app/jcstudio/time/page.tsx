import Link from "next/link";
import { redirect } from "next/navigation";
import { ArrowLeft, Clock3 } from "lucide-react";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";

export default async function TimePage() {
  if (!isSupabaseConfigured) redirect("/jcstudio");
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if (!user) redirect("/login");
  const {data:entries,error}=await db.from("practice_time_entries").select("id,matter_id,work_date,description,duration_minutes,billable,rate_minor").eq("user_id",user.id).order("work_date",{ascending:false}).limit(100);
  const minutes=(entries??[]).reduce((total,entry)=>total+entry.duration_minutes,0);
  const billable=(entries??[]).reduce((total,entry)=>total+(entry.billable?entry.duration_minutes:0),0);
  return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href="/jcstudio"><ArrowLeft size={16}/> Workspace</Link><div><span className="eyebrow dark">PRACTICE OPERATIONS</span><h1>My time entries</h1><p>Latest 100 authorised records for your account</p></div><Link href="/jcstudio/matters" className="btn btn-gold">Choose matter to record time</Link></header>
    <section className="jcstudio-panel"><div className="jcs-client-summary"><span><b>{error?"—":minutes}</b> minutes recorded in this list</span><span><b>{error?"—":billable}</b> billable minutes</span></div>{error?<p role="alert">Time records temporarily unavailable.</p>:entries?.length?entries.map(entry=><Link className="jcs-agenda-row" key={entry.id} href={`/jcstudio/matters/${entry.matter_id}`}><Clock3 size={20}/><span><b>{entry.description}</b><small>{entry.work_date} · {entry.duration_minutes} min · {entry.billable?"Billable":"Non-billable"}{entry.rate_minor===null?"":" · R"+(Number(entry.rate_minor)/100).toFixed(2)+"/hour"}</small></span></Link>):<div className="jcstudio-empty"><Clock3/><strong>No recorded time</strong><p>Record work from a matter page.</p></div>}</section><p className="jcstudio-notice">These records are not invoices, payments or trust-account transactions.</p></main>;
}
