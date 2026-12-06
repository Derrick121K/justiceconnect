import { createClient } from "@/lib/supabase/server";
import { isUuid } from "@/lib/form-data";

const headers = { "Cache-Control": "private, no-store" };
const timestamp = (date: string) => new Date(date).toISOString().replace(/[-:]/g,"").replace(/\.\d{3}/,"");
const escapeText = (text: string) => text.replaceAll("\\","\\\\").replace(/\r\n|\r|\n/g,"\\n").replace(/([,;])/g,"\\$1");

function fold(line: string) {
  let output = "", bytes = 0;
  for (const char of line) {
    const width = Buffer.byteLength(char);
    if (bytes + width > 75) { output += "\r\n "; bytes = 1; }
    output += char;
    bytes += width;
  }
  return output;
}

export async function GET(_: Request, {params}:{params:Promise<{id:string}>}) {
  const {id} = await params;
  if (!isUuid(id)) return new Response(null,{status:404,headers});
  const db = await createClient();
  const {data:{user}} = await db.auth.getUser();
  if (!user) return new Response(null,{status:401,headers});
  const {data,error} = await db.from("practice_events").select("title,starts_at,ends_at,updated_at,location,status").eq("id",id).maybeSingle();
  if (error) return new Response(null,{status:503,headers});
  if (!data) return new Response(null,{status:404,headers});
  const lines = ["BEGIN:VCALENDAR","VERSION:2.0","PRODID:-//JusticeConnect//JCStudio//EN","BEGIN:VEVENT",
    "UID:"+id+"@jcstudio","DTSTAMP:"+timestamp(data.updated_at),"DTSTART:"+timestamp(data.starts_at),"DTEND:"+timestamp(data.ends_at),
    "SUMMARY:"+escapeText(data.title),"LOCATION:"+escapeText(data.location || ""),"CLASS:PRIVATE",
    "STATUS:"+(data.status === "cancelled" ? "CANCELLED" : "CONFIRMED"),"END:VEVENT","END:VCALENDAR"];
  return new Response(lines.map(fold).join("\r\n")+"\r\n",{headers:{...headers,"Content-Type":"text/calendar; charset=utf-8","Content-Disposition":"attachment; filename=jcstudio-event.ics"}});
}
