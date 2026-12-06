"use client";
import Link from "next/link";
import { useEffect, useState, type ReactNode } from "react";

export function DesktopAccessWatch({firm,module,children}:{firm:string;module:string;children:ReactNode}) {
  const [locked,setLocked]=useState(false);
  useEffect(()=>{
    let active=true;
    let pending=false;
    async function check() {
      if(pending) return;
      pending=true;
      try {
        const result=await fetch(`/api/desktop/entitlements?firm=${encodeURIComponent(firm)}`,{cache:"no-store",signal:AbortSignal.timeout(5000)});
        if(!result.ok) {if(active) setLocked(true);return;}
        const body=await result.json();
        if(active && (!Array.isArray(body.modules) || !body.modules.includes(module))) setLocked(true);
      } catch {if(active) setLocked(true);}
      finally {pending=false;}
    }
    void check();
    const timer=window.setInterval(check,15000);
    window.addEventListener("focus",check);
    return ()=>{active=false;window.clearInterval(timer);window.removeEventListener("focus",check);};
  },[firm,module]);
  return locked ? <section className="jcstudio-panel"><p role="alert">Access could not be verified. This module is locked.</p><Link prefetch={false} href="/desktop">Return to desktop home</Link></section> : children;
}
