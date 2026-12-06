import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import {formatMinor} from "@/lib/billing-preview";
export default async function InvoicePage({params}:{params:Promise<{id:string}>}){
  if(!isSupabaseConfigured)redirect("/jcstudio");
  const {id}=await params;if(!isUuid(id))notFound();
  const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
  const {data:invoice,error}=await db.from("practice_invoices").select("id,invoice_number,client_name,status,subtotal_minor,tax_minor,total_minor,due_date,currency").eq("id",id).maybeSingle();
  if(error||!invoice)notFound();
  const items=await db.from("practice_invoice_items").select("id,description,quantity,unit_amount_minor,line_total_minor").eq("invoice_id",id).order("created_at").limit(500);
  return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href="/jcstudio/billing">← Billing workspace</Link><div><h1>{invoice.invoice_number}</h1><p>{invoice.client_name} · {invoice.status}</p></div></header><section className="jcstudio-panel"><h2>Recorded invoice line items</h2>{items.error?<p role="alert">Line items unavailable.</p>:items.data?.map(item=><div className="jcstudio-matter-row" key={item.id}><div><strong>{item.description}</strong><small>{item.quantity} × {formatMinor(item.unit_amount_minor)}</small></div><strong>{formatMinor(item.line_total_minor)}</strong></div>)}<div className="jcs-client-summary"><span>Recorded subtotal: {formatMinor(invoice.subtotal_minor)}</span><span>Recorded tax: {formatMinor(invoice.tax_minor)}</span><span><b>Recorded total: {formatMinor(invoice.total_minor)}</b></span></div><p className="jcstudio-notice">Read-only database record. Reconciliation and issuance are not enabled.</p></section></main>;
}
