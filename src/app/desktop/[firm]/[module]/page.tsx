import Link from "next/link";
import { notFound,redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import { DesktopAccessWatch } from "../../desktop-access-watch";
import { addDesktopCourtDate } from "../../actions";

type Grant={module_key:string};
type Summary={id:string;title:string;matter_number?:string;status?:string;starts_at?:string;event_type?:string};
export default async function DesktopModule({params,searchParams}:{params:Promise<{firm:string;module:string}>;searchParams:Promise<{result?:string}>}) {
  const {firm,module}=await params;
  if(!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(firm) || (module!=="matters"&&module!=="diary")) notFound();
  if(!isSupabaseConfigured) redirect("/desktop");
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if(!user) redirect("/desktop/sign-in");
  const {data:grants,error:accessError}=await db.rpc("list_my_desktop_modules",{target_firm:firm});
  if(accessError||!((grants??[]) as Grant[]).some(g=>g.module_key===module)) notFound();
  const {data,error}=await db.rpc(module==="matters"?"list_desktop_matter_summaries":"list_desktop_diary_summaries",{target_firm:firm});
  const rows=(data??[]) as Summary[];
  const {result}=await searchParams;
  const choices=module==="diary" ? await db.rpc("list_desktop_diary_matter_choices",{target_firm:firm}) : null;
  const matters=(choices?.data??[]) as Summary[];
  return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link prefetch={false} href="/desktop">← Desktop home</Link><div><h1>{module==="matters"?"Matter Management":"Court Diary"}</h1><p>{module==="matters"?"Read-only matter summaries":"Court dates in South African time"}</p></div></header>
    <DesktopAccessWatch firm={firm} module={module}>
    {module==="diary"&&<section className="jcstudio-panel">
      {result==="created"&&<p role="status">Court date added.</p>}
      {result==="invalid"&&<p role="alert">Enter a title and a valid future start and end.</p>}
      {result==="denied"&&<p role="alert">Court date not added. Check the dates and your matter permissions.</p>}
      {choices?.error&&<p role="alert">Matter choices could not be loaded.</p>}
      {matters.length>0&&<form action={addDesktopCourtDate} className="stack-form">
        <h2>Add a court date</h2><input type="hidden" name="firm" value={firm}/>
        <label>Matter<select name="matter" required><option value="">Choose a matter</option>{matters.map(m=><option value={m.id} key={m.id}>{m.matter_number} · {m.title}</option>)}</select></label>
        <label>Title<input name="title" minLength={2} maxLength={200} required/></label>
        <label>Starts (SAST)<input name="start" type="datetime-local" required/></label>
        <label>Ends (SAST)<input name="end" type="datetime-local" required/></label>
        <button className="btn btn-navy">Save court date</button>
      </form>}
    </section>}
    <section className="jcstudio-panel">
      {error ? <p role="alert">This view is temporarily unavailable.</p> : !rows.length ? <p>No records are visible to this account.</p> : rows.map(row=><article className="jcstudio-task" key={row.id}><strong>{row.title}</strong><span>{row.starts_at?new Date(row.starts_at).toLocaleString("en-ZA",{timeZone:"Africa/Johannesburg"}):row.matter_number} · {row.event_type??row.status}</span></article>)}
    </section></DesktopAccessWatch>
  </main>;
}
