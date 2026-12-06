import { Vault } from "../../documents/vault";
import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { ArrowLeft, Plus, ShieldCheck } from "lucide-react";
import { createPracticeNote, createPracticeTask, updatePracticeTask, createPracticeEvent, createPracticeTimeEntry } from "@/app/jcstudio/actions";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";

export default async function PracticeMatterDetailPage({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{error?:string;created?:string;converted?:string;note?:string;task?:string;event?:string;time?:string}>}) {
  const {id}=await params; const query=await searchParams;
  if(!isSupabaseConfigured) redirect("/jcstudio");
  const db=await createClient(); const {data:{user}}=await db.auth.getUser(); if(!user) redirect("/login");
  const {data:matter}=await db.from("practice_matters").select("id,matter_number,title,client_name,client_email,practice_area,confidential_description,status,priority,confidentiality,due_on,opened_on,firm_id,created_at").eq("id",id).maybeSingle();
  if(!matter) notFound();
  const [{data:notes},{data:tasks},{data:firm},{data:events},{data:timeEntries}] = await Promise.all([
    db.from("practice_matter_notes").select("id,note_type,body,created_at,author_user_id").eq("matter_id",id).order("created_at",{ascending:false}).limit(30),
    db.from("practice_tasks").select("id,title,status,priority,due_at,assigned_to,task_type").eq("matter_id",id).order("due_at",{ascending:true}).limit(30),
    matter.firm_id ? db.from("law_firms").select("legal_name").eq("id",matter.firm_id).maybeSingle() : Promise.resolve({data:null}),
    db.from("practice_events").select("id,title,event_type,starts_at,ends_at,location,status").eq("matter_id",id).order("starts_at",{ascending:true}).limit(50),
    db.from("practice_time_entries").select("id,work_date,description,duration_minutes,billable,rate_minor,user_id").eq("matter_id",id).order("work_date",{ascending:false}).limit(50),
  ]);
  return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href="/jcstudio/matters"><ArrowLeft size={16}/> All matters</Link><div><span className="eyebrow dark">{matter.matter_number} · {firm?.legal_name ?? "Independent practice"}</span><h1>{matter.title}</h1><p>{matter.client_name} {matter.client_email ? "· "+matter.client_email : ""}</p></div><span className="status-pill">{matter.status.replaceAll("_"," ")}</span></header><div className="jcs-report-link"><Link className="btn btn-outline-dark" href={`/jcstudio/matters/${id}/report`}>Prepare printable matter report</Link><Link className="btn btn-gold" href={`/jcstudio/matters/${id}/workflows`}>Specialist workflows</Link><Link className="btn btn-outline-dark" href={`/jcstudio/matters/${id}/conflicts`}>Conflict screening</Link><Link className="btn btn-outline-dark" href={`/jcstudio/matters/${id}/invoice`}>Create draft invoice</Link><Link className="btn btn-outline-dark" href={`/jcstudio/matters/${id}/registers`}>Specialist registers</Link><Link className="btn btn-outline-dark" href={`/jcstudio/matters/${id}/document-versions`}>Document versions &amp; review</Link></div>
    {(query.error||query.created||query.converted||query.note||query.task||query.event||query.time)&&<p className={query.error ? "form-alert error" : "form-alert success"}>{query.error ?? (query.converted?"Accepted mandate converted into a private practice matter.":query.created?"Private practice matter created.":query.note?"Internal note added.":query.event?"Diary event created.":query.time?"Time entry saved.":"Task created.")}</p>}
    <div className="jcstudio-detail-grid"><section className="jcstudio-panel"><div className="jcstudio-panel-head"><h2>Matter information</h2><span className="status-pill">{matter.priority} priority</span></div><div className="jcstudio-detail-facts"><div><small>CLIENT</small><b>{matter.client_name}</b></div><div><small>PRACTICE AREA</small><b>{matter.practice_area}</b></div><div><small>OPENED</small><b>{matter.opened_on}</b></div><div><small>TARGET DATE</small><b>{matter.due_on ?? "Not set"}</b></div><div><small>CONFIDENTIALITY</small><b>{matter.confidentiality}</b></div><div><small>MATTER STATUS</small><b>{matter.status.replaceAll("_"," ")}</b></div></div>{matter.confidential_description&&<div className="jcstudio-description"><small>INTERNAL DESCRIPTION</small><p>{matter.confidential_description}</p></div>}<p className="jcstudio-form-privacy"><ShieldCheck size={15}/> Internal matter record. Access is enforced by database row-level security.</p></section>
      <section className="jcstudio-panel"><div className="jcstudio-panel-head"><h2>Tasks</h2><span>{tasks?.length??0}</span></div>
        <form action={createPracticeTask} className="jcstudio-inline-form"><input type="hidden" name="matter_id" value={id}/><label>Task title<input name="title" required minLength={2} maxLength={200} placeholder="Add a task"/></label><div className="form-two"><label>Priority<select name="priority" defaultValue="normal"><option value="low">Low</option><option value="normal">Normal</option><option value="high">High</option><option value="urgent">Urgent</option></select></label><label>Due date<input name="due_date" type="date"/></label></div><button className="btn btn-gold" type="submit"><Plus size={14}/> Add task</button></form>
        <div className="jcstudio-task-list">{tasks?.map(t=><div className="jcstudio-task" key={t.id}><div><b>{t.title}</b><small>{t.priority} · {t.due_at?new Date(t.due_at).toLocaleDateString("en-ZA"):"No due date"}</small></div><form action={updatePracticeTask}><input type="hidden" name="task_id" value={t.id}/><input type="hidden" name="matter_id" value={id}/><select name="status" defaultValue={t.status} aria-label={`Status for ${t.title}`}><option value="todo">To do</option><option value="in_progress">In progress</option><option value="blocked">Blocked</option><option value="done">Done</option><option value="cancelled">Cancelled</option></select><button className="text-button-dark" type="submit">Save</button></form></div>)}</div>
      </section>

      <section className="jcstudio-panel">
        <div className="jcstudio-panel-head"><h2>Practice diary</h2><span>{events?.length ?? 0} events</span></div>
        <form action={createPracticeEvent} className="jcstudio-inline-form">
          <input type="hidden" name="matter_id" value={id}/>
          <label>Event title<input name="title" required minLength={2} maxLength={200} placeholder="Court appearance, consultation or filing deadline"/></label>
          <div className="form-two">
            <label>Event type<select name="event_type" defaultValue="meeting"><option value="court">Court</option><option value="consultation">Consultation</option><option value="deadline">Deadline</option><option value="meeting">Meeting</option><option value="reminder">Reminder</option><option value="filing">Filing</option><option value="other">Other</option></select></label>
            <label>Location<input name="location" maxLength={300} placeholder="Court / venue (optional)"/></label>
          </div>
          <div className="form-two"><label>Starts (South African time)<input name="starts_at" type="datetime-local" required/></label><label>Ends (South African time)<input name="ends_at" type="datetime-local" required/></label></div>
          <label>Internal diary notes<textarea name="notes" rows={3} maxLength={5000}/></label>
          <button className="btn btn-gold" type="submit"><Plus size={14}/> Add diary event</button>
        </form>
        <div className="jcstudio-task-list">{events?.length ? events.map(event=><div className="jcstudio-task" key={event.id}><div><b>{event.title}</b><small>{event.event_type.replaceAll("_"," ")} · {new Date(event.starts_at).toLocaleString("en-ZA",{timeZone:"Africa/Johannesburg"})} – {new Date(event.ends_at).toLocaleTimeString("en-ZA",{timeZone:"Africa/Johannesburg",hour:"2-digit",minute:"2-digit"})}{event.location ? " · "+event.location : ""}</small></div><span className="status-pill">{event.status}</span></div>) : <p className="jcstudio-notice">No diary events recorded for this matter.</p>}</div>
      </section>
      <section className="jcstudio-panel">
        <div className="jcstudio-panel-head"><h2>Time recording</h2><span>{timeEntries?.length ?? 0} entries</span></div>
        <form action={createPracticeTimeEntry} className="jcstudio-inline-form">
          <input type="hidden" name="matter_id" value={id}/>
          <label>Work date<input name="work_date" type="date" required/></label>
          <label>Work description<textarea name="description" rows={2} required minLength={3} maxLength={1000} placeholder="Describe the work performed"/></label>
          <div className="form-two"><label>Duration (minutes)<input name="duration_minutes" type="number" min={1} max={1440} step={1} required/></label><label>Rate (cents, optional)<input name="rate_minor" type="number" min={0} max={9007199254740991} step={1}/></label></div>
          <label>Billable work<select name="billable" defaultValue="yes"><option value="yes">Billable</option><option value="no">Non-billable</option></select></label>
          <button className="btn btn-gold" type="submit"><Plus size={14}/> Save time entry</button>
        </form>
        <div className="jcstudio-task-list">{timeEntries?.length ? timeEntries.map(entry=><div className="jcstudio-task" key={entry.id}><div><b>{entry.description}</b><small>{entry.work_date} · {entry.duration_minutes} minutes · {entry.billable ? "Billable" : "Non-billable"}{entry.rate_minor !== null ? " · R"+(entry.rate_minor/100).toFixed(2)+"/hour" : ""}</small></div></div>) : <p className="jcstudio-notice">No time recorded for this matter yet.</p>}</div>
        <p className="jcstudio-form-privacy"><ShieldCheck size={15}/> Time entries are internal records. They do not automatically create invoices or move client money.</p>
      </section>
      <Vault matter={id}/>
      <section className="jcstudio-panel jcstudio-notes-panel"><div className="jcstudio-panel-head"><h2>Internal matter notes</h2><span>{notes?.length??0}</span></div>
        <form action={createPracticeNote} className="jcstudio-inline-form"><input type="hidden" name="matter_id" value={id}/><label>Note type<select name="note_type" defaultValue="attendance"><option value="attendance">Attendance note</option><option value="research">Research</option><option value="strategy">Strategy</option><option value="client_instruction">Client instruction</option><option value="internal">Internal</option></select></label><label>Note<textarea name="body" rows={4} required maxLength={30000} placeholder="Add a confidential internal note"/></label><button className="btn btn-gold" type="submit"><Plus size={14}/> Save note</button></form>
        <div className="jcstudio-note-list">{notes?.map(n=><article key={n.id}><small>{n.note_type.replaceAll("_"," ")} · {new Date(n.created_at).toLocaleString("en-ZA")}</small><p>{n.body}</p></article>)}</div>
      </section>
    </div>
  </main>;
}
