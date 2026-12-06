"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,readFormText} from "@/lib/form-data";
export async function manageTemplate(form:FormData){
 const matter=readFormText(form,"matter_id"),firm=readFormText(form,"firm_id"),mode=readFormText(form,"mode"),template=readFormText(form,"template_id");
 if(!isUuid(matter)||!isUuid(firm))redirect("/jcstudio/matters");
 const url="/jcstudio/matters/"+matter+"/document-versions",fail=()=>redirect(url+"?error=denied");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 if(mode==="create"){
 const kind=readFormText(form,"kind"),title=readFormText(form,"title"),heading=readFormText(form,"heading"),body=readFormText(form,"body"),previous=readFormText(form,"previous");
 if(!["internal_memo","internal_checklist","client_update"].includes(kind)||title.length<2||title.length>160||heading.length>1000||body.length<5||body.length>12000||(previous&&!isUuid(previous)))return fail();
 const {error}=await db.rpc("create_firm_template",{target_firm:firm,doc_kind:kind,doc_title:title,heading,body_text:body,predecessor:previous||null});if(error)return fail();
 }else if(mode==="review"){
 const decision=readFormText(form,"decision"),note=readFormText(form,"note");
 if(!isUuid(template)||!["approved","rejected"].includes(decision)||note.length<5||note.length>500)return fail();
 const {error}=await db.rpc("review_firm_template",{target_template:template,review_decision:decision,review_note:note});if(error)return fail();
 }else if(mode==="generate"){
 const previous=readFormText(form,"previous_version");
 if(!isUuid(template)||(previous&&!isUuid(previous)))return fail();
 const {error}=await db.rpc("generate_matter_document",{target_matter:matter,target_template:template,previous_version:previous||null});if(error)return fail();
 }else return fail();
 redirect(url+"?saved=1");
}
