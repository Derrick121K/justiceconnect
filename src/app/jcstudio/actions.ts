"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isDateOnly, isEmail, isUuid, isSouthAfricanLocalDateTime, readFormText, SAFE_ACTION_ERROR } from "@/lib/form-data";

import { isPracticeWorkflow, practiceWorkflows } from "@/lib/practice-workflows";
import { parseRand, parseQuantity } from "@/lib/billing-preview";
const value = readFormText;

export async function createPracticeMatter(form: FormData) {
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");

  const title = value(form, "title");
  const clientName = value(form, "client_name");
  const email = value(form, "client_email");
  const practiceArea = value(form, "practice_area") || "General";
  const description = value(form, "description");
  const priority = value(form, "priority") || "normal";
  const dueOn = value(form, "due_on") || null;
  const firm = value(form, "firm_id") || null;
  const responsible = value(form, "responsible_user_id") || null;

  if (title.length < 8 || title.length > 180 || clientName.length < 2 || clientName.length > 160 ||
      (email !== "" && !isEmail(email)) || practiceArea.length < 2 || practiceArea.length > 120 ||
      description.length > 30000 || !["low", "normal", "high", "urgent"].includes(priority) ||
      (dueOn !== null && !isDateOnly(dueOn)) || (firm !== null && !isUuid(firm)) || (responsible !== null && !isUuid(responsible))) {
    redirect("/jcstudio/matters/new?error=Check%20the%20matter%20details%20and%20try%20again");
  }

  const { data, error } = await db.rpc("create_practice_matter", {
    target_title: title,
    target_client_name: clientName,
    target_client_email: email || null,
    target_practice_area: practiceArea,
    target_description: description || null,
    target_firm_id: firm,
    target_due_on: dueOn,
    target_priority: priority,
    target_source_mandate_id: null,
    target_responsible_user_id: responsible,
  });
  const record = Array.isArray(data) ? data[0] : data;
  const matterId = record && typeof record === "object" && "practice_matter_id" in record
    ? String(record.practice_matter_id) : "";
  if (error || !isUuid(matterId)) {
    redirect("/jcstudio/matters/new?error=" + encodeURIComponent("Matter creation was not authorised. Confirm your current practitioner or firm verification status."));
  }
  redirect(`/jcstudio/matters/${matterId}?created=1`);
}

export async function convertAcceptedMandate(form: FormData) {
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");
  const mandateId = value(form, "mandate_id");
  const firmId = value(form, "firm_id") || null;
  if (!isUuid(mandateId) || (firmId !== null && !isUuid(firmId))) {
    redirect("/jcstudio/intake?error=Invalid%20mandate%20reference");
  }
  const { data, error } = await db.rpc("create_practice_matter", {
    target_title: "Accepted marketplace mandate",
    target_client_name: "Client",
    target_client_email: null,
    target_practice_area: "General",
    target_description: null,
    target_firm_id: firmId,
    target_due_on: null,
    target_priority: "normal",
    target_source_mandate_id: mandateId,
    target_responsible_user_id: null,
  });
  const record = Array.isArray(data) ? data[0] : data;
  const matterId = record && typeof record === "object" && "practice_matter_id" in record
    ? String(record.practice_matter_id) : "";
  if (error || !isUuid(matterId)) {
    redirect("/jcstudio/intake?error=" + encodeURIComponent("Conversion requires an active accepted mandate and matching authorised firm or practitioner."));
  }
  redirect(`/jcstudio/matters/${matterId}?converted=1`);
}

export async function createPracticeNote(form: FormData) {
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");
  const matterId = value(form, "matter_id");
  const body = value(form, "body");
  const noteType = value(form, "note_type") || "attendance";
  if (!isUuid(matterId) || body.length < 1 || body.length > 30000 ||
      !["attendance", "research", "strategy", "client_instruction", "internal"].includes(noteType)) {
    redirect("/jcstudio?error=Invalid%20note%20details");
  }
  const { error } = await db.from("practice_matter_notes").insert({
    matter_id: matterId, author_user_id: user.id, body, note_type: noteType, visibility: "internal",
  });
  if (error) redirect(`/jcstudio/matters/${matterId}?error=${encodeURIComponent(SAFE_ACTION_ERROR)}`);
  redirect(`/jcstudio/matters/${matterId}?note=added`);
}

export async function createPracticeTask(form: FormData) {
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");
  const matterId = value(form, "matter_id");
  const title = value(form, "title");
  const description = value(form, "description");
  const taskType = value(form, "task_type") || "general";
  const priority = value(form, "priority") || "normal";
  const dueDate = value(form, "due_date");
  if (!isUuid(matterId) || title.length < 2 || title.length > 200 || description.length > 5000 ||
      !["general", "document", "research", "client_follow_up", "court_filing", "billing", "review"].includes(taskType) ||
      !["low", "normal", "high", "urgent"].includes(priority) || (dueDate && !isDateOnly(dueDate))) {
    redirect(`/jcstudio/matters/${matterId}?error=Check%20the%20task%20details`);
  }
  const dueAt = dueDate ? new Date(`${dueDate}T15:00:00+02:00`).toISOString() : null;
  const { error } = await db.from("practice_tasks").insert({
    matter_id: matterId, title, description: description || null, task_type: taskType, priority,
    due_at: dueAt, created_by: user.id, assigned_to: user.id,
  });
  if (error) redirect(`/jcstudio/matters/${matterId}?error=${encodeURIComponent(SAFE_ACTION_ERROR)}`);
  redirect(`/jcstudio/matters/${matterId}?task=added`);
}

export async function updatePracticeTask(form: FormData) {
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");
  const taskId = value(form, "task_id");
  const matterId = value(form, "matter_id");
  const status = value(form, "status");
  if (!isUuid(taskId) || !isUuid(matterId) || !["todo", "in_progress", "blocked", "done", "cancelled"].includes(status)) {
    redirect("/jcstudio/tasks?error=Invalid%20task%20update");
  }
  const { error } = await db.from("practice_tasks").update({
    status, completed_at: status === "done" ? new Date().toISOString() : null,
  }).eq("id", taskId).eq("matter_id", matterId);
  if (error) redirect("/jcstudio/tasks?error=" + encodeURIComponent(SAFE_ACTION_ERROR));
  redirect("/jcstudio/tasks?updated=1");
}


export async function createPracticeEvent(form: FormData) {
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");

  const matterId = value(form, "matter_id");
  const title = value(form, "title");
  const eventType = value(form, "event_type") || "meeting";
  const startsAt = value(form, "starts_at");
  const endsAt = value(form, "ends_at");
  const location = value(form, "location");
  const notes = value(form, "notes");
  const acceptedTypes = ["court", "consultation", "deadline", "meeting", "reminder", "filing", "other"];
  const localDateTime = { test: isSouthAfricanLocalDateTime };
  const starts = localDateTime.test(startsAt) ? new Date(`${startsAt}:00+02:00`) : null;
  const ends = localDateTime.test(endsAt) ? new Date(`${endsAt}:00+02:00`) : null;

  if (!isUuid(matterId) || title.length < 2 || title.length > 200 ||
      !acceptedTypes.includes(eventType) || !starts || !ends ||
      !Number.isFinite(starts.getTime()) || !Number.isFinite(ends.getTime()) ||
      ends <= starts || location.length > 300 || notes.length > 5000) {
    redirect(`/jcstudio/matters/${matterId}?error=${encodeURIComponent("Check the diary event details and try again.")}`);
  }

  const { error } = await db.from("practice_events").insert({
    matter_id: matterId,
    title,
    event_type: eventType,
    starts_at: starts.toISOString(),
    ends_at: ends.toISOString(),
    time_zone: "Africa/Johannesburg",
    location: location || null,
    notes: notes || null,
    status: "scheduled",
    created_by: user.id,
  });
  if (error) redirect(`/jcstudio/matters/${matterId}?error=${encodeURIComponent(SAFE_ACTION_ERROR)}`);
  redirect(`/jcstudio/matters/${matterId}?event=added`);
}

export async function createPracticeTimeEntry(form: FormData) {
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) redirect("/login");

  const matterId = value(form, "matter_id");
  const workDate = value(form, "work_date");
  const description = value(form, "description");
  const duration = Number(value(form, "duration_minutes"));
  const rateText = value(form, "rate_minor");
  const rateMinor = rateText === "" ? null : Number(rateText);
  const billable = value(form, "billable") === "yes";

  if (!isUuid(matterId) || !isDateOnly(workDate) ||
      description.length < 3 || description.length > 1000 ||
      !Number.isInteger(duration) || duration < 1 || duration > 1440 ||
      (rateMinor !== null && (!Number.isSafeInteger(rateMinor) || rateMinor < 0))) {
    redirect(`/jcstudio/matters/${matterId}?error=${encodeURIComponent("Check the time-entry details and try again.")}`);
  }

  const { error } = await db.from("practice_time_entries").insert({
    matter_id: matterId,
    user_id: user.id,
    work_date: workDate,
    description,
    duration_minutes: duration,
    billable,
    rate_minor: rateMinor,
  });
  if (error) redirect(`/jcstudio/matters/${matterId}?error=${encodeURIComponent(SAFE_ACTION_ERROR)}`);
  redirect(`/jcstudio/matters/${matterId}?time=added`);
}

export async function addPracticeWorkflow(form: FormData) {
  const matterId=value(form,"matter_id");
  const workflow=value(form,"workflow");
  if(!isUuid(matterId)||!isPracticeWorkflow(workflow))redirect("/jcstudio/matters?error=Invalid%20workflow");
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if(!user)redirect("/login");
  const selected=form.getAll("task").filter((entry):entry is string=>typeof entry==="string");
  const allowed:readonly string[]=practiceWorkflows[workflow].tasks;
  const titles=[...new Set(selected)].filter(title=>allowed.includes(title));
  const destination=`/jcstudio/matters/${matterId}/workflows`;
  if(!titles.length||titles.length!==new Set(selected).size)redirect(destination+"?error=Select%20valid%20workflow%20tasks");
  const {data:existing,error:lookupError}=await db.from("practice_tasks").select("title").eq("matter_id",matterId).in("title",titles);
  if(lookupError)redirect(destination+"?error="+encodeURIComponent(SAFE_ACTION_ERROR));
  const existingTitles=new Set((existing??[]).map(task=>task.title));
  const rows=titles.filter(title=>!existingTitles.has(title)).map(title=>({matter_id:matterId,title,task_type:"review",priority:"normal",created_by:user.id,assigned_to:user.id}));
  if(!rows.length)redirect(destination+"?message=Selected%20tasks%20already%20exist");
  // Single INSERT is atomic. Existing RLS authorises every row and the actor.
  const {error}=await db.from("practice_tasks").insert(rows);
  if(error)redirect(destination+"?error="+encodeURIComponent(SAFE_ACTION_ERROR));
  redirect(destination+"?message=Workflow%20tasks%20added");
}

export async function createInvoiceDraft(form: FormData) {
  const id=value(form,"matter_id");
  if(!isUuid(id))redirect("/jcstudio/billing");
  const destination=`/jcstudio/matters/${id}/invoice`;
  const db=await createClient();
  const {data:{user}}=await db.auth.getUser();
  if(!user)redirect("/login");
  const descriptions=form.getAll("description"), quantities=form.getAll("quantity"), rates=form.getAll("rate");
  const tax=parseRand(value(form,"tax"));
  const due=value(form,"due_date")||null;
  if(descriptions.length<1||descriptions.length>50||descriptions.length!==quantities.length||descriptions.length!==rates.length||tax===null||(due&&!isDateOnly(due)))redirect(destination+"?error=Check%20draft%20details");
  const items=descriptions.map((description,i)=>{
    const d=typeof description==="string"?description.trim():"";
    const q=typeof quantities[i]==="string"?String(quantities[i]):"";
    const cents=parseRand(typeof rates[i]==="string"?String(rates[i]):"");
    return d.length>=2&&d.length<=500&&parseQuantity(q)!==null&&cents!==null?{description:d,quantity:q,unit_minor:cents}:null;
  });
  if(items.some(item=>item===null))redirect(destination+"?error=Check%20line%20items");
  const {data,error}=await db.rpc("create_practice_invoice_draft",{target_matter:id,items,tax_cents:tax,target_due:due});
  if(error||typeof data!=="string"||!isUuid(data))redirect(destination+"?error="+encodeURIComponent("Draft creation unavailable or not authorised. Confirm that the reviewed billing database migration is installed."));
  redirect(`/jcstudio/billing/${data}`);
}
