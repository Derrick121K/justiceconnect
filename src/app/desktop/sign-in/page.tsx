import {redirect} from "next/navigation";
import {FormError,FormShell} from "@/components/form-shell";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {signInToDesktop} from "../actions";

export default async function DesktopSignIn({searchParams}:{searchParams:Promise<{error?:string}>}) {
  const {error}=await searchParams;
  if(isSupabaseConfigured) {
    const db=await createClient();
    const {data:{user}}=await db.auth.getUser();
    if(user) redirect("/desktop");
  }
  return <FormShell title="Welcome back to JCStudio" intro="Sign in to see the Windows modules enabled for your firm." footer={<>Use the account provided by your firm.</>}>
    <FormError error={error==="sign-in"? "Sign-in failed. Check your email and password.":undefined}/>
    <form action={signInToDesktop} className="stack-form">
      <label>Email address<input name="email" type="email" autoComplete="username" maxLength={254} required/></label>
      <label>Password<input name="password" type="password" autoComplete="current-password" maxLength={128} required/></label>
      <button className="btn btn-navy" disabled={!isSupabaseConfigured}>Sign in to JCStudio</button>
    </form>
  </FormShell>;
}
