"use server";
import {createClient} from "@/lib/supabase/server";
import {isUuid,readFormText} from "@/lib/form-data";
export type ConflictResult={matches:{id:string;matter_number:string;title:string;client_name:string;status:string}[];error:string;searched:boolean;truncated:boolean};
export async function searchConflicts(_previous:ConflictResult,form:FormData):Promise<ConflictResult>{
 const empty={matches:[],searched:false,truncated:false};
 const id=readFormText(form,"matter_id"),name=readFormText(form,"name");
 if(!isUuid(id)||name.length<3||name.length>160||/[\\%_]/.test(name))return {...empty,error:"Enter 3–160 characters without wildcard symbols."};
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)return {...empty,error:"Sign in again."};
 const {data:matter,error}=await db.from("practice_matters").select("id,firm_id").eq("id",id).maybeSingle();
 if(error||!matter)return {...empty,error:"Matter unavailable."};
 let query=db.from("practice_matters").select("id,matter_number,title,client_name,status").neq("id",id).ilike("client_name","%"+name+"%").order("updated_at",{ascending:false}).limit(51);
 query=matter.firm_id?query.eq("firm_id",matter.firm_id):query.is("firm_id",null);
 const result=await query;
 if(result.error)return {...empty,error:"Conflict search unavailable."};
 return {matches:(result.data??[]).slice(0,50),error:"",searched:true,truncated:(result.data?.length??0)>50};
}
