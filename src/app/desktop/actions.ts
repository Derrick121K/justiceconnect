"use server";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import { isEmail,isSouthAfricanLocalDateTime,isUuid,readFormText } from "@/lib/form-data";

export async function signInToDesktop(form:FormData) {
  const email=readFormText(form,"email");
  const password=form.get("password");
  if(!isSupabaseConfigured || !isEmail(email) || typeof password!=="string" || !password || password.length>128)
    redirect("/desktop/sign-in?error=sign-in");
  const db=await createClient();
  const {error}=await db.auth.signInWithPassword({email,password});
  if(error) redirect("/desktop/sign-in?error=sign-in");
  redirect("/desktop");
}

export async function signOutOfDesktop() {
  const db = await createClient();
  await db.auth.signOut({scope:"local"});
  redirect("/desktop/sign-in");
}

export async function addDesktopCourtDate(form:FormData) {
  const firm=readFormText(form,"firm");
  const matter=readFormText(form,"matter");
  if(!isUuid(firm) || !isSupabaseConfigured) redirect("/desktop");
  const path=`/desktop/${firm}/diary`;
  const title=readFormText(form,"title");
  const start=readFormText(form,"start");
  const end=readFormText(form,"end");
  if(!isUuid(matter) || title.length<2 || title.length>200 || !isSouthAfricanLocalDateTime(start) || !isSouthAfricanLocalDateTime(end) || end<=start)
    redirect(path+"?result=invalid");
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if(!user) redirect("/desktop/sign-in");
  const {error}=await db.rpc("create_desktop_court_date",{
    target_firm:firm,target_matter:matter,event_title:title,
    event_start:new Date(start+"+02:00").toISOString(),event_end:new Date(end+"+02:00").toISOString(),
  });
  redirect(path+(error?"?result=denied":"?result=created"));
}
