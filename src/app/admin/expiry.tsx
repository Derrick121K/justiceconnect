import { createClient } from "@/lib/supabase/server";
import { currentSouthAfricanDate } from "@/lib/form-data";

export async function ExpiryQueue() {
  const today = currentSouthAfricanDate();
  const horizon = currentSouthAfricanDate(new Date(Date.parse(today+"T12:00:00Z")+30*86400000));
  const db = await createClient();
  const {data,error} = await db.from("practitioner_credentials")
    .select("id,credential_type,expires_at,practitioner_id").eq("verification_status","verified")
    .lte("expires_at",horizon).order("expires_at").limit(100);
  return <section className="dash-card"><h2>Expired and upcoming credentials</h2>
    <p>First 100 verified records expiring by {horizon}, earliest first.</p>
    {error ? <p role="alert">Expiry checks unavailable.</p> : data?.length ? data.map(row=><div className="matter-row" key={row.id}>
      <div><b>{row.credential_type.replaceAll("_"," ")}</b><small>Practitioner {row.practitioner_id}</small></div>
      <span>{row.expires_at < today ? "Expired" : "Expires"} {row.expires_at}</span>
    </div>): <p>No verified credentials are due for renewal in this period.</p>}
  </section>;
}
