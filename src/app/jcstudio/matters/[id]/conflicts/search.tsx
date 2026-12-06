"use client";
import Link from "next/link";
import {useActionState} from "react";
import {searchConflicts,type ConflictResult} from "./actions";
const initial:ConflictResult={matches:[],error:"",searched:false,truncated:false};
export default function ConflictSearch({id}:{id:string}){
 const [state,action,pending]=useActionState(searchConflicts,initial);
 return <><form action={action} className="jcstudio-form"><input type="hidden" name="matter_id" value={id}/><label>Party or client name<input name="name" required minLength={3} maxLength={160}/></label><button className="btn btn-gold" disabled={pending}>{pending?"Searching…":"Search authorised client records"}</button></form><section className="jcstudio-panel">{state.error&&<p role="alert">{state.error}</p>}{state.searched&&<><h2>{state.matches.length} potential matches{state.truncated?" (more available)":""}</h2>{state.matches.map(m=><Link className="jcstudio-matter-row" key={m.id} href={`/jcstudio/matters/${m.id}`}><div><small>{m.matter_number}</small><strong>{m.client_name}</strong><span>{m.title}</span></div><span>{m.status}</span></Link>)}<p className="jcstudio-notice">A zero-match result is not conflict clearance. This search only covers client names on matters you may read in the current practice. Independently check adverse parties, related entities, former clients and inaccessible matters.</p></>}</section></>;
}
