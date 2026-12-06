import { isUuid } from "@/lib/form-data";
import { createClient } from "@/lib/supabase/server";

export async function GET(_:Request,{params}:{params:Promise<{id:string}>}) {
  const {id}=await params;
  const headers={"Cache-Control":"private, no-store","Referrer-Policy":"no-referrer"};
  if (!isUuid(id)) return new Response(null,{status:404,headers});
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if (!user) return new Response(null,{status:401,headers});
  const {data,error}=await db.from("practice_documents").select("storage_path,original_filename")
    .eq("id",id).eq("scan_status","clean").maybeSingle();
  if (error) return new Response(null,{status:503,headers});
  if (!data) return new Response(null,{status:404,headers});
  // Proxy bytes under the current user's RLS. No reusable bearer download URL is issued.
  const file=await db.storage.from("jcstudio-private").download(data.storage_path);
  if (!file.data || file.error) return new Response(null,{status:404,headers});
  const name=encodeURIComponent(data.original_filename).replaceAll("'","%27");
  return new Response(file.data,{headers:{...headers,"Content-Type":"application/octet-stream",
    "Content-Disposition":"attachment; filename*=UTF-8''"+name,"X-Content-Type-Options":"nosniff"}});
}
