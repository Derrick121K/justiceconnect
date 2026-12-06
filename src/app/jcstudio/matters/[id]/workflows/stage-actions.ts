"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText} from "@/lib/form-data";
import {isPracticeWorkflow} from "@/lib/practice-workflows";
export async function processStage(form:FormData){
 const matter=readFormText(form,"matter_id"),mode=readFormText(form,"mode"),stage=readFormText(form,"stage_id");
 if(!isUuid(matter))redirect("/jcstudio/matters");
 const url="/jcstudio/matters/"+matter+"/workflows",fail=()=>redirect(url+"?error=Invalid%20or%20unauthorised%20workflow%20operation");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 if(mode==="start"){
 const workflow=readFormText(form,"workflow");if(!isPracticeWorkflow(workflow))return fail();
 const {error}=await db.rpc("start_specialist_workflow",{target_matter:matter,workflow_name:workflow});if(error)return fail();
 }else if(mode==="schedule"){
 const date=readFormText(form,"deadline"),basis=readFormText(form,"basis");
 if(!isUuid(stage)||!isDateOnly(date)||basis.length<5||basis.length>500)return fail();
 const {error}=await db.rpc("schedule_specialist_stage",{target_stage:stage,deadline:date,basis});if(error)return fail();
 }else if(mode==="submit"){
 const evidence=readFormText(form,"evidence_id"),note=readFormText(form,"note");
 if(!isUuid(stage)||!isUuid(evidence)||note.length<5||note.length>1000)return fail();
 const {error}=await db.rpc("submit_specialist_stage",{target_stage:stage,target_evidence:evidence,submission_note:note});if(error)return fail();
 }else if(mode==="review"){
 const submission=readFormText(form,"submission_id"),decision=readFormText(form,"decision"),note=readFormText(form,"note");
 if(!isUuid(submission)||!["approved","rejected"].includes(decision)||note.length<5||note.length>1000)return fail();
 const {error}=await db.rpc("review_specialist_stage",{target_submission:submission,review_decision:decision,review_note:note});if(error)return fail();
 }else return fail();
 redirect(url+"?message=Workflow%20record%20saved");
}
