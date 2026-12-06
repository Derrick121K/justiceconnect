import {redirect} from "next/navigation";
import AdminInactivityGuard from "@/app/security/admin-inactivity-guard";
import {createClient} from "@/lib/supabase/server";
import {isSupabaseConfigured} from "@/lib/supabase/env";
export default async function ProtectedAdminLayout({children}:{children:React.ReactNode}){
 if(!isSupabaseConfigured)redirect("/login");
 const db=await createClient();
 const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:required,error}=await db.rpc("platform_mfa_required");
 if(error)throw Error("Privileged authentication guard unavailable");
 if(required!==true)redirect("/dashboard");
 const {data:assurance,error:aalError}=await db.auth.mfa.getAuthenticatorAssuranceLevel();
 if(aalError||assurance?.currentLevel!=="aal2"||assurance.nextLevel!=="aal2")redirect("/security/mfa");
 const {data:live,error:liveError}=await db.rpc("platform_session_verified");
 if(liveError||live!==true)redirect("/security/mfa");
 return <AdminInactivityGuard>{children}</AdminInactivityGuard>;
}
