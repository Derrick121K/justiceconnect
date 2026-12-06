"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,readFormText} from "@/lib/form-data";
export async function signatureAction(form:FormData){
 const matter=readFormText(form,"matter_id"),mode=readFormText(form,"mode");
 if(!isUuid(matter))redirect("/jcstudio/matters");
 const url="/jcstudio/matters/"+matter+"/document-versions",fail=()=>redirect(url+"?error=denied");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 if(mode==="request"){
 const version=readFormText(form,"version_id"),signer=readFormText(form,"signer_id"),days=Number(readFormText(form,"days"));
 if(!isUuid(version)||!isUuid(signer)||!Number.isInteger(days)||days<1||days>30)return fail();
 const {error}=await db.rpc("request_internal_signature",{target_version:version,target_signer:signer,valid_days:days});if(error)return fail();
 }else{
 const request=readFormText(form,"request_id"),hash=readFormText(form,"hash"),name=readFormText(form,"typed_name"),note=readFormText(form,"note"),accepted=form.get("accepted")==="yes";
 if(!isUuid(request)||!["signed","declined","cancelled"].includes(mode)||note.length>500||(mode!=="cancelled"&&!/^[0-9a-f]{64}$/.test(hash))||(mode==="signed"&&(!accepted||name.length<2||name.length>160)))return fail();
 const {error}=await db.rpc("respond_internal_signature",{target_request:request,response:mode,expected_hash:hash||null,signer_name:name||null,accepted,response_note:note});if(error)return fail();
 }
 redirect(url+"?saved=1");
}
