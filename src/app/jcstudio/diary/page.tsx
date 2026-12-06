import { googleCalendarUrl } from "@/lib/google-calendar";
import Link from "next/link";
import { redirect } from "next/navigation";
import { ArrowLeft, CalendarDays } from "lucide-react";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";

export default async function DiaryPage() {
  if (!isSupabaseConfigured) redirect("/jcstudio");
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if (!user) redirect("/login");
  const {data:events,error}=await db.from("practice_events").select("id,matter_id,title,event_type,starts_at,ends_at,location,status").eq("status","scheduled").gte("starts_at",new Date().toISOString()).order("starts_at").limit(100);
  const fmt=(value:string)=>new Date(value).toLocaleString("en-ZA",{dateStyle:"medium",timeStyle:"short",timeZone:"Africa/Johannesburg"});
  return <main className="jcstudio-page"><header className="jcstudio-page-head"><Link href="/jcstudio"><ArrowLeft size={16}/> Workspace</Link><div><span className="eyebrow dark">PRACTICE OPERATIONS</span><h1>Practice diary</h1><p>Upcoming authorised events · South African time · first 100 scheduled events</p></div><Link href="/jcstudio/matters" className="btn btn-gold">Choose matter to add event</Link></header>
    <section className="jcstudio-panel">{error?<p role="alert">The diary is temporarily unavailable. Try again.</p>:events?.length?events.map(event=><div key={event.id}><Link className="jcs-agenda-row" href={`/jcstudio/matters/${event.matter_id}`}><CalendarDays size={20}/><span><b>{event.title}</b><small>{fmt(event.starts_at)} – {fmt(event.ends_at)} · {event.event_type}{event.location?" · "+event.location:""}</small></span></Link><a className="jcstudio-text-link" href={`/jcstudio/diary/${event.id}/download`}>Download event details (.ics)</a> · <a href={googleCalendarUrl(event.starts_at,event.ends_at)} target="_blank" rel="noopener noreferrer">Add time to Google Calendar</a></div>):<div className="jcstudio-empty"><CalendarDays/><strong>No upcoming diary events</strong><p>Select an authorised matter and add a court date, filing deadline or consultation.</p></div>}</section>
    <p className="jcstudio-notice">Google Calendar receives the appointment time and a generic title when you select the link. The .ics file includes the event title and venue. Later diary changes require a new export.</p></main>;
}
