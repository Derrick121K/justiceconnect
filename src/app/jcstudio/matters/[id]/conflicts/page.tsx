import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import ConflictSearch from "./search";
export default async function ConflictPage({params}:{params:Promise<{id:string}>}){
 if(!isSupabaseConfigured)redirect("/jcstudio");const {id}=await params;if(!isUuid(id))notFound();const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:matter}=await db.from("practice_matters").select("id,matter_number").eq("id",id).maybeSingle();if(!matter)notFound();
 return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href={`/jcstudio/matters/${id}`}>← Matter</Link><div><h1>Preliminary conflict screening</h1><p>{matter.matter_number} · Name screening, not a professional clearance decision</p></div></header><ConflictSearch id={id}/></main>;
}
