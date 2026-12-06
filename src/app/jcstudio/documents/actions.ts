"use server";

import { randomUUID } from "node:crypto";
import { redirect } from "next/navigation";
import { isUuid, readFormText } from "@/lib/form-data";
import { createClient } from "@/lib/supabase/server";

export async function uploadDocument(form: FormData) {
  const matter = readFormText(form,"matter_id");
  if (!isUuid(matter)) redirect("/jcstudio/matters");
  const path = "/jcstudio/matters/" + matter;
  const db = await createClient();
  const {data:{user}} = await db.auth.getUser();
  if (!user) redirect("/login");
  if (process.env.JCSTUDIO_VAULT_UPLOADS !== "true") redirect(path+"?error=Uploads+are+currently+closed");
  const file = form.get("document");
  if (!(file instanceof File) || file.size < 1 || file.size > 3*1024*1024 ||
      !["application/pdf","image/png","image/jpeg"].includes(file.type) || file.name.length > 255 ||
      Array.from(file.name).some(c => c.charCodeAt(0)<32 || c==="/" || c==="\\")) redirect(path+"?error=Choose+a+PDF,+PNG+or+JPEG+up+to+3+MiB");
  const id = randomUUID();
  const objectPath = matter + "/" + id;
  const {error} = await db.from("practice_documents").insert({id,matter_id:matter,uploaded_by:user.id,
    storage_path:objectPath,original_filename:file.name,mime_type:file.type,size_bytes:file.size});
  if (error) redirect(path+"?error=Document+registration+failed");
  const result = await db.storage.from("jcstudio-private").upload(objectPath,file,{contentType:file.type,upsert:false});
  if (result.error) redirect(path+"?error=Upload+failed.+Select+the+file+to+retry.");
  redirect(path+"#documents");
}
