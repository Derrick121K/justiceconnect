"use client";
import {useEffect,useState,useRef} from "react";
import {createBrowserClient} from "@supabase/ssr";
const IDLE_MS=15*60*1000;
export default function AdminInactivityGuard({children}:{children:React.ReactNode}){
 const [locked,setLocked]=useState(false),[failed,setFailed]=useState(false);
 const closing=useRef(false);
 const [db]=useState(()=>createBrowserClient(process.env.NEXT_PUBLIC_SUPABASE_URL!,process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!));
 async function signOut(){
  if(closing.current)return;closing.current=true;setLocked(true);setFailed(false);
  try{const {error}=await db.auth.signOut({scope:"local"});if(error)throw Error();window.location.replace("/login?message=Administrator%20session%20ended%20after%20inactivity");}
  catch{setFailed(true);closing.current=false;}
 }
 useEffect(()=>{
  let deadline=Date.now()+IDLE_MS;
  let timeout:ReturnType<typeof setTimeout>;
  let disposed=false;
  async function end(){
   if(disposed||closing.current)return;
   closing.current=true;setLocked(true);setFailed(false);
   try{const {error}=await db.auth.signOut({scope:"local"});if(error)throw Error();window.location.replace("/login?message=Administrator%20session%20ended%20after%20inactivity");}
   catch{setFailed(true);closing.current=false;}
  }
  function check(){if(Date.now()>=deadline){void end();return;}clearTimeout(timeout);timeout=setTimeout(check,Math.max(0,deadline-Date.now()));}
  function activity(){if(Date.now()>=deadline){void end();return;}deadline=Date.now()+IDLE_MS;check();}
  const events=["pointerdown","keydown","scroll","touchstart"] as const;
  for(const event of events)window.addEventListener(event,activity,{passive:true});
  document.addEventListener("visibilitychange",check);
  window.addEventListener("focus",check);
  check();
  return()=>{disposed=true;clearTimeout(timeout);for(const event of events)window.removeEventListener(event,activity);document.removeEventListener("visibilitychange",check);window.removeEventListener("focus",check);};
 },[db]);
 if(locked)return <main className="auth-page"><div className="auth-card"><h1>Administrator workspace locked</h1><p>{failed?"The sign-out request failed. The workspace remains hidden. Retry sign-out before leaving this device.":"Ending the inactive session."}</p>{failed&&<button className="btn btn-navy" onClick={signOut}>Retry sign-out</button>}</div></main>;
 return <>{children}</>;
}
