"use client";
import {useState} from "react";
import {createBrowserClient} from "@supabase/ssr";
export default function MfaChallenge({factorId,destination}:{factorId:string|null;destination:string}){
 const [factor,setFactor]=useState(factorId),[secret,setSecret]=useState(""),[code,setCode]=useState(""),[busy,setBusy]=useState(false),[error,setError]=useState("");
 const [db]=useState(()=>createBrowserClient(process.env.NEXT_PUBLIC_SUPABASE_URL!,process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!));
 async function enroll(){
  setBusy(true);setError("");
  try{const {data,error}=await db.auth.mfa.enroll({factorType:"totp"});if(error||!data)throw Error();setFactor(data.id);setSecret(data.totp.secret);}
  catch{setError("Authenticator setup failed. Sign out and retry or contact your authorised administrator.");}finally{setBusy(false);}
 }
 async function verify(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();if(!factor||!/^\d{6}$/.test(code))return;
  setBusy(true);setError("");
  try{
   const challenge=await db.auth.mfa.challenge({factorId:factor});if(challenge.error||!challenge.data)throw Error();
   const result=await db.auth.mfa.verify({factorId:factor,challengeId:challenge.data.id,code});if(result.error)throw Error();
   setSecret("");setCode("");window.location.assign(destination);
  }catch{setError("Verification failed. Enter the current code from your authenticator.");setCode("");}finally{setBusy(false);}
 }
 return <div className="stack-form">{!factor?<><p>Add a time-based authenticator entry to your authenticator app using the setup key. Do not share this key.</p><button className="btn btn-navy" disabled={busy} onClick={enroll}>Set up authenticator</button></>:<>{secret&&<div><p>In your authenticator app, create a time-based account named JusticeConnect using this setup key:</p><code style={{overflowWrap:"anywhere"}}>{secret}</code><p>Keep this key private. Enter the generated code below.</p></div>}<form className="stack-form" onSubmit={verify}><label>Authenticator code<input value={code} onChange={e=>setCode(e.target.value.replace(/\D/g,"").slice(0,6))} inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" required/></label><button className="btn btn-navy" disabled={busy||code.length!==6}>Verify authenticator</button></form></>}{error&&<p role="alert" className="form-alert error">{error}</p>}</div>;
}
