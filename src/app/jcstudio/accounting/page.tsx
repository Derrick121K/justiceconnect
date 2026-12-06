import Link from "next/link";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
export default async function Accounting(){
 if(!isSupabaseConfigured)redirect("/jcstudio");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const firms=await db.from("firm_members").select("firm_id,firm_role,law_firms(legal_name,status,verification_status)").eq("user_id",user.id).eq("status","active").in("firm_role",["owner","administrator"]);
 type Firm={firm_id:string;law_firms:{legal_name:string;status:string;verification_status:string}|null};
 const rows=(firms.data??[]) as unknown as Firm[];
 return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href="/jcstudio">← Workspace</Link><div><span className="eyebrow dark">BUSINESS ACCOUNTING</span><h1>Accounting workspace</h1><p>Internal business journal and trial balance. No trust accounts or payment execution.</p></div></header><section className="jcstudio-panel">{firms.error?<p role="alert">Firm list unavailable.</p>:rows.filter(r=>r.law_firms?.status==="active"&&r.law_firms?.verification_status==="verified").map(r=><Link className="jcstudio-matter-row" key={r.firm_id} href={"/jcstudio/accounting/"+r.firm_id}>{r.law_firms?.legal_name}</Link>)}{!rows.length&&!firms.error&&<p>An active, verified firm administrator is required.</p>}</section></main>;
}
