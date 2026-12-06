import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import {specialistModules,getSpecialistKind} from "@/lib/specialist-records";
import {formatMinor} from "@/lib/billing-preview";
import SpecialistForm,{type SpecialistRecord} from "./form";
export default async function Registers({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{error?:string;saved?:string;kind?:string;page?:string}>}){
 if(!isSupabaseConfigured)redirect("/jcstudio");const {id}=await params;const q=await searchParams;if(!isUuid(id))notFound();
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:matter}=await db.from("practice_matters").select("id,matter_number,title").eq("id",id).maybeSingle();if(!matter)notFound();
 const kind=q.kind&&getSpecialistKind(q.kind)?q.kind:"";
 const page=Math.min(1000,Math.max(1,Number(q.page)||1));let query=db.from("practice_specialist_records").select("id,kind,title,external_reference,party_name,event_on,due_on,amount_minor,details,status",{count:"exact"}).eq("matter_id",id).order("created_at",{ascending:false}).order("id").range((Math.floor(page)-1)*25,Math.floor(page)*25-1);if(kind)query=query.eq("kind",kind);
 const {data,error,count}=await query;const records=(data??[]) as SpecialistRecord[];
 return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href={`/jcstudio/matters/${id}`}>← Matter</Link><div><h1>Specialist registers</h1><p>{matter.matter_number} · {matter.title}</p></div></header>
 {q.error&&<p role="alert" className="form-alert error">{q.error}</p>}{q.saved&&<p className="form-alert success">Register record saved.</p>}
 {error?<p role="alert" className="jcstudio-notice">Registers unavailable. The database change must be installed and your matter access verified before use.</p>:<div className="jcstudio-detail-grid"><section className="jcstudio-panel"><h2>Add a record</h2><SpecialistForm matterId={id}/></section><section className="jcstudio-panel"><h2>Saved records ({count??"—"})</h2><form method="get" className="jcstudio-inline-form"><label>Filter<select name="kind" defaultValue={kind}><option value="">All register types</option>{Object.values(specialistModules).map(m=><optgroup key={m.label} label={m.label}>{Object.entries(m.records).map(([key,labels])=><option key={key} value={key}>{labels[0]}</option>)}</optgroup>)}</select></label><button className="btn btn-outline-dark">Apply</button></form>
 {!records.length&&<p>No records in this view.</p>}{records.map(record=><details className="jcs-record-detail" key={record.id}><summary><b>{record.title}</b> · {getSpecialistKind(record.kind)?.labels[0]} · {record.status.replaceAll("_"," ")}{record.amount_minor!=null?" · "+formatMinor(record.amount_minor):""}</summary><SpecialistForm matterId={id} record={record}/></details>)}
 <div className="jcs-pagination">{page>1&&<Link href={`?kind=${kind}&page=${Math.floor(page)-1}`}>Previous</Link>}{(count??0)>Math.floor(page)*25&&<Link href={`?kind=${kind}&page=${Math.floor(page)+1}`}>Next</Link>}</div></section></div>}
 <p className="jcstudio-notice">Registers are internal records, not court submissions, legal instruments, statutory deadlines, invoices or financial postings. A completed record does not certify legal completion.</p></main>
}
