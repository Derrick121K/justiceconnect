import Link from "next/link";
import {notFound} from "next/navigation";
export default function BoardDemo(){
 if(process.env.NEXT_PUBLIC_JC_BOARD_PILOT!=="true"||process.env.NEXT_PUBLIC_SUPABASE_URL!=="http://127.0.0.1:57421")notFound();
 const products=[
 {title:"JusticeConnect",description:"Client enquiries, practitioner directory, mandates, messaging, consultations and confidential compliance reports.",href:"/dashboard"},
 {title:"JCStudio",description:"Matter management, diary, time, specialist registers, draft invoice review, people and payroll.",href:"/jcstudio"},
 {title:"Compliance Centre",description:"Credential review, expiry oversight, complaint and incident investigation.",href:"/admin"},
 {title:"Platform Administration",description:"Restricted platform metrics and audit history.",href:"/platform-admin"},
 ];
 return <main className="workspace-page"><div className="wrap workspace-content"><span className="eyebrow dark">JMSE KAPA HOLDINGS (PTY) LTD</span><h1>JusticeConnect board presentation</h1><p>Four connected applications · Isolated fictional data · Local Windows-compatible pilot</p><div className="board-pilot-links">{products.map(p=><section className="dash-card" key={p.title}><h2>{p.title}</h2><p>{p.description}</p><Link className="btn btn-navy" href={p.href}>Open workspace</Link></section>)}</div><div className="dash-card"><h2>Presentation boundaries</h2><p>Switch accounts through sign out and sign in using private local pilot credentials. No real client records, professional credentials, payments, electronic signatures, legal filings or trust funds are represented by these fixtures.</p><Link className="quick-link" href="/login">Sign in with a fictional account →</Link></div></div></main>;
}
