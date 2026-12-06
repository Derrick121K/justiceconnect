import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import { signOutOfDesktop } from "./actions";

type Firm={firm_id:string;legal_name:string};
type Grant={module_key:string};
const modules = {matters:"Matter Management",diary:"Court Diary"} as const;

export default async function DesktopHome() {
  if(!isSupabaseConfigured) return <main className="jcstudio-page"><h1>Desktop workspace unavailable</h1></main>;
  const db = await createClient();
  const {data:{user}} = await db.auth.getUser();
  if(!user) redirect("/desktop/sign-in");
  const {data,error} = await db.rpc("list_my_desktop_firms");
  const firms = (data ?? []) as Firm[];
  const workspaces = await Promise.all(firms.map(async firm=>{
    const {data,error} = await db.rpc("list_my_desktop_modules",{target_firm:firm.firm_id});
    return {...firm, grants:(data ?? []) as Grant[], unavailable:!!error};
  }));
  return <main className="jcstudio-page">
    <header className="jcstudio-page-head"><div><h1>JCStudio for Windows</h1><p>Open the modules enabled for your firm. This pilot supports matter viewing and adding court dates.</p></div>
      <form action={signOutOfDesktop}><button className="btn btn-navy">Sign out</button></form></header>
    {error ? <p role="alert">Desktop access could not be checked. Try again.</p> : !workspaces.length ? <p>Desktop access is not active for your account.</p> : workspaces.map(firm=><section className="jcstudio-panel" key={firm.firm_id}>
      <h2>{firm.legal_name}</h2>
      {firm.unavailable ? <p role="alert">The firm’s module access could not be checked.</p> : !firm.grants.some(g=>Object.hasOwn(modules,g.module_key)) ? <p>No supported modules are enabled in this test build.</p> :
      firm.grants.filter(g=>Object.hasOwn(modules,g.module_key)).map(g=><p key={g.module_key}><Link prefetch={false} className="btn btn-navy" href={`/desktop/${firm.firm_id}/${g.module_key}`}>{modules[g.module_key as keyof typeof modules]}</Link></p>)}
    </section>)}
  </main>;
}
