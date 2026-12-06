import {SensitiveMfaNotice} from "@/app/security/sensitive-mfa-notice";
import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {isUuid,currentSouthAfricanDate} from "@/lib/form-data";
import {formatMinor} from "@/lib/billing-preview";
import {businessAccounts,accountLabel} from "@/lib/business-ledger";
import {proposeJournal,reviewJournal} from "../actions";
type Review={decision:string;note:string;created_at:string};
type Journal={id:string;effective_on:string;reference:string;description:string;debit_account:string;credit_account:string;amount_minor:number;created_by:string;practice_business_journal_reviews:Review[]|Review|null};
type Balance={account_code:string;debit_minor:number;credit_minor:number;balance_minor:number};
export default async function FirmAccounting({params,searchParams}:{params:Promise<{firm:string}>;searchParams:Promise<{error?:string;saved?:string}>}){
 if(!isSupabaseConfigured)redirect("/jcstudio");
 const {firm}=await params,q=await searchParams;if(!isUuid(firm))notFound();
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:membership}=await db.from("firm_members").select("firm_id,law_firms(legal_name,status,verification_status)").eq("firm_id",firm).eq("user_id",user.id).eq("status","active").in("firm_role",["owner","administrator"]).maybeSingle();
 const f=membership?.law_firms as unknown as {legal_name:string;status:string;verification_status:string}|null;
 if(!f||f.status!=="active"||f.verification_status!=="verified")notFound();
 const today=currentSouthAfricanDate();
 const [journal,trial]=await Promise.all([db.from("practice_business_journals").select("id,effective_on,reference,description,debit_account,credit_account,amount_minor,created_by,practice_business_journal_reviews(decision,note,created_at)").eq("firm_id",firm).order("created_at",{ascending:false}).limit(100),db.rpc("business_trial_balance",{target_firm:firm,as_of:today})]);
 const records=(journal.data??[]) as unknown as Journal[],balances=(trial.data??[]) as Balance[];
 const available=!journal.error&&!trial.error;
 return <main className="jcstudio-page"><SensitiveMfaNotice/><header className="jcstudio-page-head"><Link href="/jcstudio/accounting">← Accounting</Link><div><h1>{f.legal_name} · Business accounting</h1><p>Independent approval · ZAR · Business funds only</p></div><Link className="btn btn-outline-dark" href={"/jcstudio/accounting/"+firm+"/trust"}>Trust pilot &amp; bank comparisons</Link><Link className="btn btn-outline-dark" href={"/jcstudio/accounting/"+firm+"/reconciliation"}>Bank transaction matching</Link></header>
 <p className="jcstudio-notice">Internal journal foundation only. No trust transactions, bank execution, tax invoice issuance or certified accounting reports.</p>
 {q.error&&<p role="alert" className="form-alert error">Entry denied or invalid. Confirm the details, unique reference and independent reviewer.</p>}{q.saved&&<p className="form-alert success">Entry recorded.</p>}
 {!available?<section className="jcstudio-panel"><p role="alert">Accounting migration is not installed or unavailable. No entries can be submitted here.</p></section>:<>
 <section className="jcstudio-panel"><h2>Trial balance · posted entries to {today}</h2>{balances.length?balances.map(b=><div className="jcstudio-matter-row" key={b.account_code}><strong>{accountLabel(b.account_code)}</strong><div><span>Debit {formatMinor(Number(b.debit_minor))}</span><span>Credit {formatMinor(Number(b.credit_minor))}</span><strong>Net {formatMinor(Number(b.balance_minor))}</strong></div></div>):<p>No posted entries.</p>}<p>Only independently posted journals contribute to the balance.</p></section>
 <section className="jcstudio-panel"><h2>Propose business journal</h2><form action={proposeJournal} className="jcstudio-inline-form"><input type="hidden" name="firm_id" value={firm}/><label>Date<input type="date" name="date" defaultValue={today} max={today} required/></label><label>Unique reference<input name="reference" minLength={2} maxLength={100} required/></label><label>Description<textarea name="description" minLength={5} maxLength={500} required/></label><label>Debit account<select name="debit">{businessAccounts.map(c=><option key={c} value={c}>{accountLabel(c)}</option>)}</select></label><label>Credit account<select name="credit" defaultValue="capital">{businessAccounts.map(c=><option key={c} value={c}>{accountLabel(c)}</option>)}</select></label><label>Amount (R)<input name="amount" inputMode="decimal" placeholder="100.00" required/></label><button className="btn btn-gold">Submit for independent review</button></form></section>
 <section className="jcstudio-panel"><h2>Journal register · latest 100</h2>{records.length?records.map(j=>{const r=Array.isArray(j.practice_business_journal_reviews)?j.practice_business_journal_reviews[0]:j.practice_business_journal_reviews;return <div className="jcstudio-panel" key={j.id}><div className="jcstudio-matter-row"><div><strong>{j.reference} · {j.description}</strong><small>{j.effective_on} · Debit {accountLabel(j.debit_account)} / credit {accountLabel(j.credit_account)}</small></div><div><strong>{formatMinor(j.amount_minor)}</strong><span className="status-pill">{r?.decision??"pending"}</span></div></div>{r?<p>{r.note}</p>:j.created_by===user.id?<p>Another firm administrator must review this entry.</p>:<form action={reviewJournal} className="jcstudio-inline-form"><input type="hidden" name="firm_id" value={firm}/><input type="hidden" name="journal_id" value={j.id}/><label>Decision<select name="decision"><option value="posted">Post</option><option value="rejected">Reject</option></select></label><label>Review note<input name="note" required minLength={5} maxLength={500}/></label><button className="btn btn-gold">Record review</button></form>}</div>}):<p>No journals.</p>}</section></>}</main>;
}
