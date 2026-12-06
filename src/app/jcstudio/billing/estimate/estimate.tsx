"use client";
import {useEffect,useState} from "react";
import {calculateLine,formatMinor,parseRand} from "@/lib/billing-preview";
type Line={description:string;rate:string;quantity:string};
export default function Estimate(){
  const [firm,setFirm]=useState("");const [client,setClient]=useState("");const [logo,setLogo]=useState("");const [error,setError]=useState("");
  const [lines,setLines]=useState<Line[]>([{description:"",rate:"0.00",quantity:"1"}]);const [tax,setTax]=useState("0.00");
  useEffect(()=>()=>{if(logo)URL.revokeObjectURL(logo);},[logo]);
  const amounts=lines.map(line=>calculateLine(line.rate,line.quantity));
  const taxMinor=parseRand(tax);
  const valid=firm.trim().length>1&&client.trim().length>1&&lines.every(line=>line.description.trim().length>1)&&amounts.every(a=>a!==null)&&taxMinor!==null;
  const subtotal=amounts.reduce<number>((sum,a)=>sum+(a??0),0);
  function update(index:number,field:keyof Line,value:string){setLines(old=>old.map((line,i)=>i===index?{...line,[field]:value}:line));}
  return <><div className="jcs-document-controls"><label>Company name<input value={firm} onChange={e=>setFirm(e.target.value)} maxLength={160}/></label><label>Client name<input value={client} onChange={e=>setClient(e.target.value)} maxLength={160}/></label><label>Company logo<input type="file" accept="image/png,image/jpeg" onChange={e=>{const file=e.target.files?.[0];if(!file){setLogo("");setError("");return;}if(!["image/png","image/jpeg"].includes(file.type)||file.size>2097152){setError("Choose PNG or JPEG under 2 MB.");setLogo("");e.target.value="";return;}setError("");setLogo(URL.createObjectURL(file));}}/></label>{error&&<p role="alert">{error}</p>}
    <div className="jcs-estimate-lines">{lines.map((line,i)=><div key={i} className="jcs-estimate-line"><label>Service<input value={line.description} onChange={e=>update(i,"description",e.target.value)} maxLength={500}/></label><label>Quantity<input inputMode="decimal" value={line.quantity} onChange={e=>update(i,"quantity",e.target.value)}/></label><label>Rate (R)<input inputMode="decimal" value={line.rate} onChange={e=>update(i,"rate",e.target.value)}/></label><button type="button" disabled={lines.length===1} onClick={()=>setLines(old=>old.filter((_,index)=>index!==i))}>Remove</button></div>)}</div>
    <button type="button" disabled={lines.length>=50} className="btn btn-outline-dark" onClick={()=>setLines(old=>[...old,{description:"",quantity:"1",rate:"0.00"}])}>Add line</button><label>Tax amount (R, manually approved)<input inputMode="decimal" value={tax} onChange={e=>setTax(e.target.value)}/></label>
    <button type="button" className="btn btn-gold" disabled={!valid} onClick={()=>window.print()}>Print draft / Save PDF</button><p>Draft only. No automatic tax determination, database posting, payment or trust transaction. All fields stay in this browser session.</p></div>
    <article className="jcs-print-document"><header><div>{logo&&
      // eslint-disable-next-line @next/next/no-img-element
      <img src={logo} alt="Company logo" className="jcs-doc-logo"/>}<h2>{firm||"Company name"}</h2><p>Prepared for {client||"Client name"}</p></div><div><h1>Fee estimate</h1><p>DRAFT — NOT AN INVOICE</p></div></header><table><thead><tr><th>Service</th><th>Qty</th><th>Rate</th><th>Amount</th></tr></thead><tbody>{lines.map((line,i)=><tr key={i}><td>{line.description||"Service description"}</td><td>{line.quantity}</td><td>{parseRand(line.rate)===null?"Invalid":formatMinor(parseRand(line.rate)!)}</td><td>{amounts[i]===null?"Invalid":formatMinor(amounts[i]!)}</td></tr>)}</tbody></table><p>Subtotal: {formatMinor(subtotal)}</p><p>Tax (entered manually): {taxMinor===null?"Invalid":formatMinor(taxMinor)}</p><h2>Total: {valid?formatMinor(subtotal+taxMinor!):"Complete valid details"}</h2><footer className="jcs-document-footer">Draft estimate for professional approval. Not a tax invoice, receipt or payment request.</footer></article></>;
}
