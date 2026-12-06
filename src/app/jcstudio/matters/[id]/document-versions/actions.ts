"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,readFormText} from "@/lib/form-data";
export async function saveVersion(form:FormData){
 const matter=readFormText(form,"matter_id"),kind=readFormText(form,"kind"),title=readFormText(form,"title"),body=readFormText(form,"body"),previous=readFormText(form,"previous");
 if(!isUuid(matter))redirect("/jcstudio/matters");
 const url="/jcstudio/matters/"+matter+"/document-versions";
 if(!["internal_memo","internal_checklist","client_update"].includes(kind)||title.length<2||title.length>160||body.length<5||body.length>20000||(previous&&!isUuid(previous)))redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("save_practice_document_version",{target_matter:matter,kind,doc_title:title,doc_body:body,previous_version:previous||null});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
export async function acknowledgeVersion(form:FormData){
 const matter=readFormText(form,"matter_id"),id=readFormText(form,"version_id"),hash=readFormText(form,"hash");
 if(!isUuid(matter))redirect("/jcstudio/matters");
 const url="/jcstudio/matters/"+matter+"/document-versions";
 if(!isUuid(id)||!/^\w{64}$/.test(hash)||form.get("accepted")!=="yes")redirect(url+"?error=invalid");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {error}=await db.rpc("acknowledge_practice_document",{target_version:id,expected_hash:hash,accepted:true});
 redirect(url+(error?"?error=denied":"?saved=1"));
}
