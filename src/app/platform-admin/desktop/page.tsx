import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import { setDesktopAccess } from "./actions";

type Firm = { firm_id: string; legal_name: string; eligible: boolean; enabled: boolean };

export default async function DesktopAdmin({searchParams}: {searchParams: Promise<{q?: string; result?: string}>}) {
  if (!isSupabaseConfigured) redirect("/login");
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");
  const {data:roles} = await db.from("user_roles").select("role").eq("user_id",user.id);
  if (!roles?.some(row=>row.role==="super_admin")) redirect("/dashboard");
  const {q,result} = await searchParams;
  const search = typeof q==="string" ? q.trim().slice(0,100) : "";
  const { data, error } = await db.rpc("list_desktop_entitlement_firms", { search_text: search });
  const firms = (data ?? []) as Firm[];
  return <main className="jcstudio-page">
    <header className="jcstudio-page-head"><Link href="/platform-admin">← Platform Administration</Link><div><h1>Windows desktop access</h1><p>Firms start locked. Only active, verified firms can be unlocked. Web access is unaffected.</p></div></header>
    <section className="jcstudio-panel">
      <form className="stack-form"><label>Find a firm<input name="q" defaultValue={search} maxLength={100}/></label><button className="btn btn-navy">Search</button></form>
      {result==="saved" && <p role="status">Desktop access updated.</p>}
      {result==="denied" && <p role="alert">Change not saved. You need a verified firm for new grants and a super admin session verified with multi-factor authentication.</p>}
      {result==="invalid" && <p role="alert">Select a firm and an access decision.</p>}
      {error ? <p role="alert">Desktop access controls are not available in this environment.</p> : <div className="jcstudio-task-list">{firms.length===0 && <p>No matching firms.</p>}
        {firms.map(firm=><form action={setDesktopAccess} className="jcstudio-task" key={firm.firm_id}>
          <div><b>{firm.legal_name}</b><small>{firm.enabled && firm.eligible ? "Unlocked" : "Locked"}</small></div>
          <input type="hidden" name="firm" value={firm.firm_id}/>
          <button className="btn btn-navy" type="submit" name="decision" value={firm.enabled?"revoke":"grant"} disabled={!firm.eligible && !firm.enabled}>{firm.enabled?"Revoke access":"Unlock access"}</button>
        </form>)}</div>}
    </section>
  </main>;
}
