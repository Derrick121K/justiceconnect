import {createClient} from "@/lib/supabase/server";
export async function VaultSecurityPanel(){
 const db=await createClient();
 const {data,error}=await db.rpc("vault_security_summary");
 if(error||!data)return <section className="jcstudio-panel"><h2>Vault security</h2><p role="alert">Scanner health is unavailable. Do not open intake.</p></section>;
 const health=data as {scanner_ready:boolean;manual_intake_enabled:boolean;effective_intake_enabled:boolean;last_report_at:string|null;pending:number;pending_over_hour:number;infected:number;scan_errors:number;rejected_not_purged:number};
 return <section className="jcstudio-panel"><h2>Vault security monitoring</h2><p><strong>{health.scanner_ready?"Recent scanner self-test reported":"Scanner offline, stale or unhealthy"}</strong> · Last report: {health.last_report_at??"Never"}</p><p>Manual intake: {health.manual_intake_enabled?"Enabled":"Closed"} · Effective intake: {health.effective_intake_enabled?"Open":"Closed"}</p><div className="jcstudio-stat-grid">{[["Pending",health.pending],["Pending over 1 hour",health.pending_over_hour],["Infected",health.infected],["Scan errors",health.scan_errors],["Rejected files not purged",health.rejected_not_purged]].map(([label,count])=><article key={label}><span>{label}</span><b>{count}</b></article>)}</div><p>Reports expire after 15 minutes. This screen displays aggregate operational indicators only. A reported self-test does not establish live scanner acceptance or guarantee absence of malware.</p></section>;
}
