import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
import {FormShell} from "@/components/form-shell";
import {signOut} from "@/app/actions";
import MfaChallenge from "./challenge";
export default async function SecurityMfaPage(){
 if(!isSupabaseConfigured)redirect("/login");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:required,error}=await db.rpc("platform_mfa_required");
 if(error)throw Error("Privileged authentication guard unavailable");
 if(required!==true)redirect("/dashboard");
 const {data:roles}=await db.from("user_roles").select("role").eq("user_id",user.id);
 const destination=roles?.some(r=>r.role==="super_admin")?"/platform-admin":"/admin";
 const {data:assurance}=await db.auth.mfa.getAuthenticatorAssuranceLevel();
 if(assurance?.currentLevel==="aal2"&&assurance.nextLevel==="aal2"){
 const {data:live}=await db.rpc("platform_session_verified");
 if(live===true)redirect(destination);
 }
 const {data:factors,error:factorError}=await db.auth.mfa.listFactors();
 return <FormShell title="Administrator verification" intro="A verified authenticator is mandatory for privileged JusticeConnect access.">
 {factorError?<p role="alert">Could not load authenticator factors. Sign out and try again.</p>:<MfaChallenge factorId={factors?.totp.find(f=>f.status==="verified")?.id??null} destination={destination}/>}
 <form action={signOut}><button className="btn btn-outline-dark">Sign out</button></form>
 </FormShell>;
}
