import Link from "next/link";
import { notFound,redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import { DesktopAccessWatch } from "../../desktop-access-watch";

type Grant={module_key:string};
type Summary={id:string;title:string;matter_number?:string;status?:string;starts_at?:string;event_type?:string};
export default async function DesktopModule({params}:{params:Promise<{firm:string;module:string}>}) {
  const {firm,module}=await params;
  if(!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(firm) || (module!=="matters"&&module!=="diary")) notFound();
  if(!isSupabaseConfigured) redirect("/desktop");
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if(!user) redirect("/login?desktop=1");
  const {data:grants,error:accessError}=await db.rpc("list_my_desktop_modules",{target_firm:firm});
  if(accessError||!((grants??[]) as Grant[]).some(g=>g.module_key===module)) notFound();
  const {data,error}=await db.rpc(module==="matters"?"list_desktop_matter_summaries":"list_desktop_diary_summaries",{target_firm:firm});
  const rows=(data??[]) as Summary[];
  return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link prefetch={false} href="/desktop">← Desktop home</Link><div><h1>{module==="matters"?"Matter Management":"Court Diary"}</h1><p>Read-only Windows workspace</p></div></header>
    <DesktopAccessWatch firm={firm} module={module}><section className="jcstudio-panel">
      {error ? <p role="alert">This view is temporarily unavailable.</p> : !rows.length ? <p>No records are visible to this account.</p> : rows.map(row=><article className="jcstudio-task" key={row.id}><strong>{row.title}</strong><span>{row.starts_at?new Date(row.starts_at).toLocaleString("en-ZA",{timeZone:"Africa/Johannesburg"}):row.matter_number} · {row.event_type??row.status}</span></article>)}
    </section></DesktopAccessWatch>
  </main>;
}
