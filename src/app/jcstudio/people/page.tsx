import Link from "next/link";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {firstRelated,type Related} from "@/lib/types/relations";
export default async function PeopleIndex(){
 if(!isSupabaseConfigured)redirect("/jcstudio");const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data,error}=await db.from("firm_members").select("firm_id,firm_role,law_firms(legal_name,status,verification_status)").eq("user_id",user.id).eq("status","active");
 const firms=(data??[]).map(m=>({...m,firm:firstRelated(m.law_firms as Related<{legal_name:string;status:string;verification_status:string}>)})).filter(m=>m.firm?.status==="active"&&m.firm.verification_status==="verified");
 return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href="/jcstudio">← Workspace</Link><div><h1>People & payroll</h1><p>Choose your verified firm.</p></div></header><section className="jcstudio-panel">{error?<p role="alert">Memberships unavailable.</p>:firms.length?firms.map(m=><Link key={m.firm_id} className="jcstudio-matter-row" href={`/jcstudio/people/${m.firm_id}`}><strong>{m.firm?.legal_name}</strong><span>{m.firm_role}</span></Link>):<p>No active verified firm memberships. Employee self-service is only available within an authorised firm.</p>}</section></main>
}
