import Link from "next/link";
import {createClient} from "@/lib/supabase/server";
export async function SensitiveMfaNotice(){
 const db=await createClient();
 const {data:verified}=await db.rpc("sensitive_session_verified");
 return <p className="jcstudio-notice">{verified===true?"Authenticator session verified. Existing matter and role permissions still apply.":<>Sensitive approvals, issuance and signing require a verified authenticator. <Link href="/security/mfa">Verify your account</Link> before continuing.</>}</p>;
}
