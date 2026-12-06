import Link from "next/link";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import Estimate from "./estimate";
export default async function EstimatePage(){
 if(!isSupabaseConfigured)redirect("/jcstudio");const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:roles,error}=await db.from("user_roles").select("role").eq("user_id",user.id);
 const {data:membership}=await db.from("firm_members").select("firm_id").eq("user_id",user.id).eq("status","active").limit(1);
 if(error||(!roles?.some(row=>["individual_practitioner","firm_owner","firm_admin","firm_practitioner"].includes(row.role))&&!membership?.length))redirect("/dashboard");
 return <main className="jcstudio-page"><div className="jcs-document-controls"><Link href="/jcstudio/billing">← Billing workspace</Link></div><Estimate/></main>;
}
