import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import {formatMinor} from "@/lib/billing-preview";
import PrintMatterReport from "@/app/jcstudio/matters/[id]/report/print-report";
export default async function IssuedPayslip({params}:{params:Promise<{firm:string;id:string}>}){
 if(!isSupabaseConfigured)redirect("/jcstudio");
 const {firm,id}=await params;if(!isUuid(firm)||!isUuid(id))notFound();
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:p,error}=await db.from("practice_issued_payslips").select("id,employer_name,employer_address,employee_name,employee_number,occupation,period_start,gross_minor,paye_minor,uif_minor,other_minor,other_description,net_minor,paid_on").eq("firm_id",firm).eq("id",id).maybeSingle();if(error||!p)notFound();
 return <main className="jcstudio-page"><div className="jcs-document-controls"><Link href={"/jcstudio/people/"+firm}>← People and payroll</Link></div><PrintMatterReport><header><div><h2>{p.employer_name}</h2><p>{p.employer_address}</p><p>{p.employee_name} · {p.employee_number}</p><p>{p.occupation}</p></div><div><h1>Reviewed fixed-salary payslip</h1><p>Period: {p.period_start.slice(0,7)}</p><p>Recorded payment date: {p.paid_on}</p></div></header><table><thead><tr><th>Earnings / deductions</th><th>Amount (ZAR)</th></tr></thead><tbody>{[["Gross earnings",p.gross_minor],["PAYE",p.paye_minor],["UIF",p.uif_minor],["Other deductions",p.other_minor],["Net pay",p.net_minor]].map(([label,amount])=><tr key={String(label)}><th>{label}</th><td>{formatMinor(Number(amount))}</td></tr>)}</tbody></table>{p.other_description&&<p>Other deductions: {p.other_description}</p>}<footer className="jcs-document-footer">Confidential issued record of reviewed fixed salary and externally reported payment. Not independent proof of bank settlement or statutory submission.</footer></PrintMatterReport></main>;
}
