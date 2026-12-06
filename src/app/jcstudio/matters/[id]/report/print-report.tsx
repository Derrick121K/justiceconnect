"use client";
import { useEffect, useState } from "react";

export default function PrintMatterReport({children}:{children:React.ReactNode}) {
  const [logo,setLogo]=useState<File|null>(null);
  const [url,setUrl]=useState("");
  const [error,setError]=useState("");
  useEffect(()=>{
    if(!logo)return;
    const objectUrl=URL.createObjectURL(logo);
    setUrl(objectUrl);
    return ()=>URL.revokeObjectURL(objectUrl);
  },[logo]);
  return <>
    <div className="jcs-document-controls">
      <label>Firm logo (optional, PNG/JPEG up to 2 MB)<input type="file" accept="image/png,image/jpeg" onChange={event=>{
        const file=event.target.files?.[0];
        if(!file){setLogo(null);setUrl("");setError("");return;}
        if(!["image/png","image/jpeg"].includes(file.type)||file.size>2*1024*1024){setError("Choose a PNG or JPEG image under 2 MB.");event.target.value="";setLogo(null);setUrl("");return;}
        setError("");setLogo(file);
      }}/></label>
      <button type="button" className="btn btn-gold" onClick={()=>window.print()}>Print / save as PDF</button>
      {error&&<p role="alert">{error}</p>}
      <p>Logo is used only for this local print preview; it is not uploaded or saved to firm settings.</p>
    </div>
    <article className="jcs-print-document">
      {logo&&url&&
        // eslint-disable-next-line @next/next/no-img-element
        <img className="jcs-doc-logo" src={url} alt="Firm logo"/>}
      {children}
    </article>
  </>;
}
