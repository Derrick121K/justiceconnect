"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,isDateOnly,readFormText,SAFE_ACTION_ERROR} from "@/lib/form-data";
import {parseRand} from "@/lib/billing-preview";
const read=readFormText;
export async function savePeopleRecord(form:FormData){
 const firm=read(form,"firm_id"),employee=read(form,"employee_id"),mode=read(form,"mode");
 if(!isUuid(firm))redirect("/jcstudio/people");
 const destination=`/jcstudio/people/${firm}`;
 const fail=()=>redirect(destination+"?error="+encodeURIComponent(SAFE_ACTION_ERROR));
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 if(mode==="employee"){
  const name=read(form,"name"),number=read(form,"number"),position=read(form,"position"),type=read(form,"employment_type"),start=read(form,"started_on"),linked=read(form,"user_id");
  if(name.length<2||name.length>160||number.length<2||number.length>40||position.length<2||position.length>120||!["permanent","fixed_term","part_time","contractor"].includes(type)||!isDateOnly(start)||(linked&&!isUuid(linked)))return fail();
  const result=await db.from("practice_employees").insert({firm_id:firm,user_id:linked||null,employee_number:number,full_name:name,position_title:position,employment_type:type,started_on:start}).select("id").maybeSingle();if(result.error||!result.data)return fail();
 }else if(mode==="attendance"||mode==="leave"){
  if(!isUuid(employee))return fail();
  const description=read(form,"description");if(description.length>1000)return fail();
  if(mode==="attendance"){
   const date=read(form,"work_on"),minutes=Number(read(form,"minutes"));if(!isDateOnly(date)||!Number.isInteger(minutes)||minutes<1||minutes>1440)return fail();
   const result=await db.from("practice_attendance").insert({firm_id:firm,employee_id:employee,work_on:date,minutes,description}).select("id").maybeSingle();if(result.error||!result.data)return fail();
  }else{
   const start=read(form,"starts_on"),end=read(form,"ends_on"),type=read(form,"leave_type");if(!isDateOnly(start)||!isDateOnly(end)||end<start||!["annual","sick","family_responsibility","unpaid","other"].includes(type))return fail();
   const result=await db.from("practice_leave_requests").insert({firm_id:firm,employee_id:employee,starts_on:start,ends_on:end,leave_type:type,description}).select("id").maybeSingle();if(result.error||!result.data)return fail();
  }
 }else if(mode==="review"){
  const id=read(form,"record_id"),category=read(form,"category"),status=read(form,"status");
  if(!isUuid(id)||!["attendance","leave"].includes(category)||!["approved","rejected"].includes(status))return fail();
  const result=await db.from(category==="attendance"?"practice_attendance":"practice_leave_requests").update({status}).eq("firm_id",firm).eq("id",id).eq("status","pending").select("id").maybeSingle();if(result.error||!result.data)return fail();
 }else if(mode==="employee_status"){
  const status=read(form,"status");if(!isUuid(employee)||!["active","inactive"].includes(status))return fail();
  const result=await db.from("practice_employees").update({status}).eq("firm_id",firm).eq("id",employee).select("id").maybeSingle();if(result.error||!result.data)return fail();
 }else if(mode==="payroll"){
  const period=read(form,"period")+"-01",gross=parseRand(read(form,"gross")),paye=parseRand(read(form,"paye")),uif=parseRand(read(form,"uif")),other=parseRand(read(form,"other")),notes=read(form,"notes");
  if(!isUuid(employee)||!isDateOnly(period)||gross===null||paye===null||uif===null||other===null||gross<paye+uif+other||notes.length>1000)return fail();
  const result=await db.from("practice_payroll_drafts").insert({firm_id:firm,employee_id:employee,period_start:period,gross_minor:gross,paye_minor:paye,uif_minor:uif,other_minor:other,notes}).select("id").maybeSingle();if(result.error||!result.data)return fail();
 }else return fail();
 redirect(destination+"?saved=1");
}
