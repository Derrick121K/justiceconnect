"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

const path = "/platform-admin/desktop";

export async function setDesktopAccess(form: FormData) {
  const firm = form.get("firm");
  const decision = form.get("decision");
  if (typeof firm !== "string" || !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(firm) || (decision !== "grant" && decision !== "revoke")) redirect(path + "?result=invalid");
  const db = await createClient();
  const {data:{user}} = await db.auth.getUser();
  if (!user) redirect("/login");
  const { error } = await db.rpc("set_desktop_entitlement", { target_firm: firm, allow_desktop: decision === "grant" });
  redirect(path + "?result=" + (error ? "denied" : "saved"));
}
