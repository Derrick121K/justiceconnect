"use server";
import {redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid,readFormText} from "@/lib/form-data";
export async function reviewInvoice(form:FormData){
 const id=readFormText(form,"invoice_id");if(!isUuid(id))redirect("/jcstudio/billing");
 const destination=`/jcstudio/billing/${id}`;
 const decision=readFormText(form,"decision"),note=readFormText(form,"note");
 if(!["approved","rejected"].includes(decision)||note.length<5||note.length>2000)redirect(destination+"?error=Check%20review%20details");
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data,error}=await db.rpc("review_practice_invoice",{target_invoice:id,review_decision:decision,review_note:note});
 if(error||typeof data!=="string"||!isUuid(data))redirect(destination+"?error="+encodeURIComponent("Review denied or already recorded. A different authorised matter manager must review a valid draft."));
 redirect(destination+"?reviewed=1");
}
