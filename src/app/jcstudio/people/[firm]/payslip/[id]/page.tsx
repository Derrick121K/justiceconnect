import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid} from "@/lib/form-data";
import {formatMinor} from "@/lib/billing-preview";
import PrintMatterReport from "@/app/jcstudio/matters/[id]/report/print-report";
export default async function Payslip({params}:{params:Promise<{firm:string;id:string}>}){
 if(!isSupabaseConfigured)redirect("/jcstudio");const {firm,id}=await params;if(!isUuid(firm)||!isUuid(id))notFound();const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:payroll,error}=await db.from("practice_payroll_drafts").select("id,employee_id,period_start,gross_minor,paye_minor,uif_minor,other_minor,net_minor").eq("firm_id",firm).eq("id",id).maybeSingle();if(error||!payroll)notFound();
 const [{data:employee},{data:company}]=await Promise.all([db.from("practice_employees").select("employee_number,full_name,position_title").eq("firm_id",firm).eq("id",payroll.employee_id).maybeSingle(),db.from("law_firms").select("legal_name").eq("id",firm).maybeSingle()]);if(!employee||!company)notFound();
 return <main className="jcstudio-page"><div className="jcs-document-controls"><Link href={`/jcstudio/people/${firm}`}>← People and payroll</Link></div><PrintMatterReport><header><div><h2>{company.legal_name}</h2><p>Employee: {employee.full_name} · {employee.employee_number}</p><p>{employee.position_title}</p></div><div><h1>Payroll draft</h1><p>Period: {payroll.period_start.slice(0,7)}</p><strong>DRAFT · NOT ISSUED</strong></div></header><table><thead><tr><th>Earnings / deductions</th><th>Amount (ZAR)</th></tr></thead><tbody>{[["Gross earnings",payroll.gross_minor],["PAYE",payroll.paye_minor],["UIF",payroll.uif_minor],["Other deductions",payroll.other_minor],["Net amount",payroll.net_minor]].map(([label,amount])=><tr key={label}><th>{label}</th><td>{formatMinor(amount)}</td></tr>)}</tbody></table><footer className="jcs-document-footer">Confidential draft. Not an issued payslip or proof of payment. All deduction amounts require statutory and payroll review.</footer></PrintMatterReport></main>
}
