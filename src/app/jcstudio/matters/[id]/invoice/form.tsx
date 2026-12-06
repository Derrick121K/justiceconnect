"use client";
import {useState} from "react";
import {createInvoiceDraft} from "@/app/jcstudio/actions";
import {calculateLine,formatMinor,parseRand} from "@/lib/billing-preview";
export default function InvoiceDraftForm({matterId}:{matterId:string}){
 const [lines,setLines]=useState([{key:0,description:"",quantity:"1",rate:"0.00"}]);const [nextKey,setNextKey]=useState(1);const [tax,setTax]=useState("0.00");
 const amounts=lines.map(line=>calculateLine(line.rate,line.quantity));const taxAmount=parseRand(tax);const total=amounts.reduce<number>((sum,n)=>sum+(n??0),0);
 const valid=lines.every(line=>line.description.trim().length>=2)&&amounts.every(n=>n!==null)&&taxAmount!==null;
 return <form action={createInvoiceDraft} className="jcstudio-form"><input type="hidden" name="matter_id" value={matterId}/>
 {lines.map((line,index)=><div className="jcs-estimate-line" key={line.key}><label>Service<input name="description" required maxLength={500} minLength={2} value={line.description} onChange={e=>setLines(old=>old.map((l,i)=>i===index?{...l,description:e.target.value}:l))}/></label><label>Quantity<input name="quantity" required inputMode="decimal" value={line.quantity} onChange={e=>setLines(old=>old.map((l,i)=>i===index?{...l,quantity:e.target.value}:l))}/></label><label>Rate (ZAR)<input name="rate" required inputMode="decimal" value={line.rate} onChange={e=>setLines(old=>old.map((l,i)=>i===index?{...l,rate:e.target.value}:l))}/></label><button type="button" disabled={lines.length===1} onClick={()=>setLines(old=>old.filter(l=>l.key!==line.key))}>Remove</button></div>)}
 <button type="button" className="btn btn-outline-dark" disabled={lines.length>=50} onClick={()=>{setLines(old=>[...old,{key:nextKey,description:"",quantity:"1",rate:"0.00"}]);setNextKey(nextKey+1);}}>Add line</button>
 <label>Manually reviewed tax amount (ZAR)<input name="tax" value={tax} inputMode="decimal" onChange={e=>setTax(e.target.value)} required/></label><label>Proposed due date<input type="date" name="due_date"/></label>
 <p>Draft subtotal: {formatMinor(total)} · Total: {valid?formatMinor(total+taxAmount!):"Check all fields"}</p>
 <button type="submit" className="btn btn-gold" disabled={!valid}>Save immutable draft</button><p className="jcstudio-notice">This creates a draft only. No invoice is issued and no payment or trust-account entry is made.</p></form>
}
