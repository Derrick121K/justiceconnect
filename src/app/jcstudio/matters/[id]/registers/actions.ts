"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText,SAFE_ACTION_ERROR} from "@/lib/form-data";
import {getSpecialistKind,recordStatuses} from "@/lib/specialist-records";
import {parseRand} from "@/lib/billing-preview";
export async function saveSpecialistRecord(form:FormData){
 const id=readFormText(form,"matter_id"),recordId=readFormText(form,"record_id"),kind=readFormText(form,"kind");
 if(!isUuid(id))redirect("/jcstudio/matters");
 const destination=`/jcstudio/matters/${id}/registers`;
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const title=readFormText(form,"title"),reference=readFormText(form,"reference"),party=readFormText(form,"party"),eventOn=readFormText(form,"event_on"),dueOn=readFormText(form,"due_on"),details=readFormText(form,"details"),amount=readFormText(form,"amount"),status=readFormText(form,"status")||"open";
 const amountMinor=amount?parseRand(amount):null;
 if(!getSpecialistKind(kind)||title.length<2||title.length>200||reference.length>160||party.length>200||details.length>10000||(eventOn&&!isDateOnly(eventOn))||(dueOn&&!isDateOnly(dueOn))||(amount&&amountMinor===null)||!recordStatuses.some(s=>s===status)||(recordId&&!isUuid(recordId)))redirect(destination+"?error=Check%20record%20details");
 const values={title,external_reference:reference||null,party_name:party||null,event_on:eventOn||null,due_on:dueOn||null,details,amount_minor:amountMinor};
 const result=recordId?await db.from("practice_specialist_records").update({...values,status}).eq("id",recordId).eq("matter_id",id).eq("kind",kind).select("id").maybeSingle():await db.from("practice_specialist_records").insert({...values,matter_id:id,kind}).select("id").maybeSingle();
 if(result.error||!result.data)redirect(destination+"?error="+encodeURIComponent(SAFE_ACTION_ERROR));
 redirect(destination+"?saved=1");
}
