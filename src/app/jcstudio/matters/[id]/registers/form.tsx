"use client";
import {useState} from "react";
import {specialistModules,getSpecialistKind,recordStatuses} from "@/lib/specialist-records";
import {saveSpecialistRecord} from "./actions";
export type SpecialistRecord={id:string;kind:string;title:string;external_reference:string|null;party_name:string|null;event_on:string|null;due_on:string|null;amount_minor:number|null;details:string;status:string};
export default function SpecialistForm({matterId,record}:{matterId:string;record?:SpecialistRecord}){
 const [kind,setKind]=useState(record?.kind??"court_case");const item=getSpecialistKind(kind);
 return <form action={saveSpecialistRecord} className="jcstudio-inline-form"><input type="hidden" name="matter_id" value={matterId}/>{record&&<input type="hidden" name="record_id" value={record.id}/>}
 <label>Register type{record?<><input type="hidden" name="kind" value={kind}/><span>{item?.labels[0]}</span></>:<select name="kind" value={kind} onChange={e=>setKind(e.target.value)}>{Object.values(specialistModules).map(m=><optgroup key={m.label} label={m.label}>{Object.entries(m.records).map(([id,labels])=><option key={id} value={id}>{labels[0]}</option>)}</optgroup>)}</select>}</label>
 <label>Title<input name="title" required minLength={2} maxLength={200} defaultValue={record?.title}/></label><div className="form-two"><label>{item?.labels[1]??"Reference"}<input name="reference" maxLength={160} defaultValue={record?.external_reference??""}/></label><label>{item?.labels[2]??"Party"}<input name="party" maxLength={200} defaultValue={record?.party_name??""}/></label></div>
 <div className="form-two"><label>Relevant date<input name="event_on" type="date" defaultValue={record?.event_on??""}/></label><label>Reviewed target date<input name="due_on" type="date" defaultValue={record?.due_on??""}/></label></div><label>Reference amount (ZAR, optional)<input name="amount" inputMode="decimal" defaultValue={record?.amount_minor==null?"":(record.amount_minor/100).toFixed(2)}/></label><label>Internal details<textarea name="details" rows={3} maxLength={10000} defaultValue={record?.details}/></label>
 {record&&<label>Record status<select name="status" defaultValue={record.status}>{recordStatuses.map(s=><option key={s} value={s}>{s.replaceAll("_"," ")}</option>)}</select></label>}
 <button className="btn btn-gold" type="submit">{record?"Save changes":"Add register record"}</button></form>
}
