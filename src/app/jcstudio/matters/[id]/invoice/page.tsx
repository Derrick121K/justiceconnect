import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import InvoiceDraftForm from "./form";
export default async function CreateInvoice({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{error?:string}>}){
 if(!isSupabaseConfigured)redirect("/jcstudio");const {id}=await params;if(!isUuid(id))notFound();const query=await searchParams;
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:matter}=await db.from("practice_matters").select("id,matter_number").eq("id",id).maybeSingle();
 if(!matter){const {data:invoice}=await db.from("practice_invoices").select("id").eq("matter_id",id).limit(1).maybeSingle();if(!invoice)notFound();}
 return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href="/jcstudio/billing">← Billing</Link><div><h1>New draft invoice</h1><p>{matter?.matter_number??"Authorised billing record"}</p></div></header>{query.error&&<p role="alert" className="form-alert error">{query.error}</p>}<InvoiceDraftForm matterId={id}/></main>;
}
