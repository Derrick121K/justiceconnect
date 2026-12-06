"use server";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
export async function signOutOfDesktop() {
  const db = await createClient();
  await db.auth.signOut({scope:"local"});
  redirect("/login?desktop=1");
}
