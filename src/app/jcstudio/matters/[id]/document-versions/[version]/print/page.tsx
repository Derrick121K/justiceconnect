import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {createClient} from "@/lib/supabase/server";
import {isUuid} from "@/lib/form-data";
import PrintMatterReport from "@/app/jcstudio/matters/[id]/report/print-report";
export default async function PrintableVersion({params}:{params:Promise<{id:string;version:string}>}){
 const {id,version}=await params;if(!isUuid(id)||!isUuid(version))notFound();
 const db=await createClient();const {data:{user}}=await db.auth.getUser();if(!user)redirect("/login");
 const {data:d,error}=await db.from("practice_document_versions").select("id,title,body,content_hash,created_at").eq("matter_id",id).eq("id",version).maybeSingle();if(error||!d)notFound();
 return <main className="jcstudio-page"><div className="jcs-document-controls"><Link href={"/jcstudio/matters/"+id+"/document-versions"}>← Document versions</Link></div><PrintMatterReport><header><h1>{d.title}</h1><strong>INTERNAL DRAFT · NOT EXECUTED</strong></header><p className="jcs-preserve">{d.body}</p><footer className="jcs-document-footer"><p>Version {d.id} · {d.created_at}</p><p style={{overflowWrap:"anywhere"}}>SHA-256 {d.content_hash}</p><p>Prepared in JCStudio. No external issuance or legal execution implied.</p></footer></PrintMatterReport></main>;
}
