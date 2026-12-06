import Link from "next/link";
import { MapPin, Search, ShieldCheck } from "lucide-react";
import { SiteHeader } from "@/components/site-header";
import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";
import type { DirectoryProfile } from "@/lib/directory";

export default async function LawyersPage({searchParams}: {
  searchParams: Promise<{q?:string; location?:string; practice?:string; remote?:string; page?:string}>;
}) {
  const params = await searchParams;
  const q = String(params.q ?? "").slice(0,160);
  const location = String(params.location ?? "").slice(0,160);
  const practice = String(params.practice ?? "").slice(0,120);
  const remote = params.remote === "yes";
  const page = Math.max(1,Math.min(100000,Number.parseInt(String(params.page),10) || 1));
  const pageUrl = (n:number) => "/lawyers?" + new URLSearchParams({q,location,practice,remote:remote?"yes":"",page:String(n)});
  let rows: DirectoryProfile[] = [];
  let failed = false, hasNext = false;
  if (isSupabaseConfigured) {
    const db = await createClient();
    const {data,error} = await db.rpc("search_practitioner_directory",{
      search_text:q, location_text:location, practice_text:practice, remote_only:remote, page_offset:(page-1)*20
    });
    failed = Boolean(error);
    hasNext = (data?.length ?? 0) > 20;
    rows = (data ?? []).slice(0,20);
  }
  return (
    <main className="directory-page">
      <SiteHeader />
      <section className="directory-hero">
        <div className="wrap">
          <div className="eyebrow">SOUTH AFRICAN LEGAL NETWORK</div>
          <h1>
            Find the right <em>legal professional.</em>
          </h1>
          <p>
            Search verified practitioner profiles. Verification status is displayed separately
            from qualifications and experience.
          </p>
          <form className="directory-search" action="/lawyers">
            <label>
              <Search size={17} />
              <input name="q" defaultValue={q} placeholder="Name or legal practice" />
            </label>
            <label>
              <MapPin size={17} />
              <input name="location" defaultValue={location} placeholder="City, town or province" />
            </label>
            <label><input name="practice" defaultValue={practice} placeholder="Practice area" aria-label="Practice area"/></label>
            <label><input name="remote" type="checkbox" value="yes" defaultChecked={remote}/> Remote available</label>
            <button className="btn btn-gold">Search</button>
          </form>
        </div>
      </section>

      <section className="wrap directory-results">
        <div className="section-heading">
          <div>
            <div className="eyebrow dark">PRACTITIONER DIRECTORY</div>
            <h2>Practitioner results</h2>
          </div>
          <span className="privacy-chip">
            <ShieldCheck size={14} /> Verified profiles only
          </span>
        </div>

        {!isSupabaseConfigured ? (
          <div className="empty-state">
            <p>
              Directory is ready to connect. Configure Supabase and populate verified
              practitioner profiles to publish results.
            </p>
          </div>
        ) : failed ? <p role="alert">Directory search is temporarily unavailable.</p> : rows.length ? (
          <div className="profile-grid">
            {rows.map((practitioner) => {
              const practiceNames = practitioner.practice_names;
              return (
                <article className="profile-card" key={practitioner.id}>
                  <div className="profile-avatar">
                    {practitioner.public_name.slice(0, 1).toUpperCase()}
                  </div>
                  <div className="profile-verified">
                    <ShieldCheck size={14} /> LPC verification recorded
                  </div>
                  <h3>
                    <Link href={`/lawyers/${practitioner.id}`}>{practitioner.public_name}</Link>
                  </h3>
                  <p className="profile-type">
                    {practitioner.practitioner_type.replaceAll("_", " ")}
                  </p>
                  <p>
                    {practitioner.biography ||
                      "This practitioner has not added a public biography."}
                  </p>
                  <div className="profile-meta">
                    {practitioner.years_experience ?? 0} years&apos; experience · {practitioner.accepts_remote_matters
                      ? "Remote matters accepted"
                      : "Contact for availability"}
                  </div>
                  <small className="form-hint">{practiceNames.join(" · ")}</small>
                </article>
              );
            })}
          </div>
        ) : (
          <div className="empty-state">
            <Search size={28} />
            <b>No verified profiles found</b>
            <p>Try another search, or check again as more practitioners complete verification.</p>
            <Link href="/professionals/join" className="text-link">
              Are you a practitioner? Join the network →
            </Link>
          </div>
        )}
        <nav aria-label="Search results pages">{page>1 && <Link href={pageUrl(page-1)}>Previous page </Link>}{hasNext && <Link href={pageUrl(page+1)}>Next page</Link>}</nav>
      </section>
    </main>
  );
}
