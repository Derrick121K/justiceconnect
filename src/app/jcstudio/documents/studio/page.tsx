import Link from "next/link";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import DocumentStudio from "./editor";
import {firstRelated,type Related} from "@/lib/types/relations";
export default async function DocumentPage(){
 if(!isSupabaseConfigured)redirect("/jcstudio");const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const [roles,memberships]=await Promise.all([db.from("user_roles").select("role").eq("user_id",user.id),db.from("firm_members").select("firm_id,law_firms(legal_name)").eq("user_id",user.id).eq("status","active").limit(2)]);
 if(roles.error||memberships.error||(!roles.data?.some(r=>["individual_practitioner","firm_owner","firm_admin","firm_practitioner"].includes(r.role))&&!memberships.data?.length))redirect("/dashboard");
 const firm=memberships.data?.length===1?firstRelated(memberships.data[0].law_firms as Related<{legal_name:string}>):null;
 return <main className="jcstudio-page"><div className="jcs-document-controls"><Link href="/jcstudio">← Workspace</Link><h1>Document Studio</h1><Link href="/jcstudio/billing/estimate">Itemised fee estimate</Link></div><DocumentStudio firmName={firm?.legal_name??""}/></main>;
}
