import {SensitiveMfaNotice} from "@/app/security/sensitive-mfa-notice";
import Link from "next/link";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {formatMinor} from "@/lib/billing-preview";
export default async function BillingPage(){
  if(!isSupabaseConfigured)redirect("/jcstudio");
  const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
  const {data:invoices,error}=await db.from("practice_invoices").select("id,invoice_number,client_name,status,total_minor,currency,due_date,created_at").order("created_at",{ascending:false}).limit(100);
  return <main className="jcstudio-page"><SensitiveMfaNotice/><header className="jcstudio-page-head"><Link href="/jcstudio">← Workspace</Link><div><span className="eyebrow dark">FINANCE</span><h1>Billing workspace</h1><p>Authorised invoice records · Latest 100 · ZAR</p></div><Link href="/jcstudio/billing/estimate" className="btn btn-gold">Prepare draft fee estimate</Link><Link href="/jcstudio/accounting" className="btn btn-outline-dark">Business accounting</Link></header>
    <section className="jcstudio-panel">{error?<p role="alert">Billing records unavailable.</p>:invoices?.length?<div className="jcstudio-matter-list">{invoices.map(invoice=><Link href={`/jcstudio/billing/${invoice.id}`} className="jcstudio-matter-row" key={invoice.id}><div><small>{invoice.invoice_number}</small><strong>{invoice.client_name}</strong><span>{invoice.due_date??"No due date"}</span></div><div><strong>{formatMinor(invoice.total_minor)}</strong><span className="status-pill">{invoice.status.replaceAll("_"," ")}</span></div></Link>)}</div>:<p>No invoice records available to your billing role.</p>}</section>
    <p className="jcstudio-notice">Create drafts from an authorised matter after the atomic billing migration has been installed. Drafts can be independently reviewed after the review database change is installed. Controlled non-VAT fee invoice issuance and independently reviewed manual business receipt allocations are available after the relevant database change. Bank execution, tax determination and trust accounting remain disabled. Fee estimates are local draft previews, not accounting transactions.</p></main>;
}
