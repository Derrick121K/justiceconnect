import { createClient } from "@/lib/supabase/server";
import { uploadDocument } from "./actions";

export async function Vault({matter}:{matter:string}) {
  const db = await createClient();
  const {data,error} = await db.from("practice_documents").select("id,original_filename,scan_status")
    .eq("matter_id",matter).order("created_at",{ascending:false}).limit(100);
  return <section id="documents" className="jcstudio-panel"><h2>Private matter documents</h2>
    {process.env.JCSTUDIO_VAULT_UPLOADS === "true" && <form action={uploadDocument} className="jcstudio-inline-form">
      <input type="hidden" name="matter_id" value={matter}/>
      <label>PDF, PNG or JPEG up to 3 MiB<input type="file" required name="document" accept="application/pdf,image/png,image/jpeg"/></label>
      <button className="btn btn-gold">Upload for scanning</button>
    </form>}
    {error ? <p>Document vault unavailable.</p> : data?.length ? <ul>{data.map(d=><li key={d.id}>
      {d.scan_status==="clean" ? <a href={`/jcstudio/documents/${d.id}/download`}>{d.original_filename}</a> : d.original_filename} · {d.scan_status}
    </li>)}</ul> : <p>No documents in this matter.</p>}
  </section>;
}
