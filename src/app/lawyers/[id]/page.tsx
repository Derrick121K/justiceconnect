import Link from "next/link";
import { notFound } from "next/navigation";
import { ArrowLeft, ShieldCheck } from "lucide-react";
import { SiteHeader } from "@/components/site-header";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import type { DirectoryProfile } from "@/lib/directory";
import { isUuid } from "@/lib/form-data";

export default async function LawyerProfile({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  if (!isSupabaseConfigured) notFound();

  const db = await createClient();
  if (!isUuid(id)) notFound();
  const {data,error} = await db.rpc("search_practitioner_directory",{profile_id:id});
  if (error) throw new Error("Practitioner profile unavailable");
  const profile: DirectoryProfile | undefined = data?.[0];
  if (!profile) notFound();
  const areas = profile.practice_names;
  const locations = profile.location_names;

  return (
    <main className="directory-page">
      <SiteHeader />
      <section className="wrap directory-results">
        <Link href="/lawyers" className="text-link">
          <ArrowLeft size={15} /> Back to directory
        </Link>
        <article className="profile-detail">
          <div className="profile-avatar">{profile.public_name.slice(0, 1).toUpperCase()}</div>
          <div className="profile-verified">
            <ShieldCheck size={14} /> Professional verification recorded
          </div>
          <h1>{profile.public_name}</h1>
          <p className="profile-type">{profile.practitioner_type.replaceAll("_", " ")}</p>
          <p>{profile.biography || "No public biography has been provided."}</p>
          <h2>Practice areas</h2>
          <div className="tag-list">
            {areas.map((area) => <span key={area}>{area}</span>)}
          </div>
          <h2>Service coverage</h2>
          <p>
            {locations.length
              ? Array.from(new Set(locations)).join(" · ")
              : "Coverage details available on enquiry"}
          </p>
          <p>
            {profile.years_experience ?? 0} years&apos; experience · {profile.accepts_remote_matters
              ? "Remote matters accepted"
              : "Remote availability not listed"}
          </p>
          <div className="form-alert">
            A verification indicator is not a guarantee of competence, good standing,
            availability or legal outcome. Confirm suitability and engagement terms directly.
          </div>
          <Link href="/register" className="btn btn-gold">Create an account to connect</Link>
        </article>
      </section>
    </main>
  );
}
