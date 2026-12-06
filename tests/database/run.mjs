// Minimal Auth and Storage schema for testing PostgreSQL policies and migration order.
import {PGlite} from '@electric-sql/pglite';
import {postgis} from '@electric-sql/pglite-postgis';
import {pgcrypto} from '@electric-sql/pglite/contrib/pgcrypto';
import {citext} from '@electric-sql/pglite/contrib/citext';
import fs from 'node:fs/promises';
const db = new PGlite({extensions:{postgis,pgcrypto,citext}});
try {
await db.exec(`create role authenticated; create role service_role bypassrls; create role anon;
create schema auth; create schema extensions; create schema storage;
set search_path=public,extensions;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
grant usage on schema auth,storage to authenticated,anon;
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(id uuid default gen_random_uuid(),bucket_id text,name text,unique(bucket_id,name));
alter table storage.objects enable row level security;
grant select,insert,delete,update on storage.objects to authenticated;
`);
const dir=process.cwd()+'/supabase/migrations/';
for(const file of (await fs.readdir(dir)).sort()){process.stdout.write(file+' ');await db.exec(await fs.readFile(dir+file,'utf8'));console.log('ok')}
await db.exec("set role anon");
await db.query("select * from public.search_practitioner_directory()");
await db.exec("reset role");
await db.exec(await fs.readFile(new URL("./vault-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/atomic-draft-invoices.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./billing-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/specialist-people-registers.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./specialist-people-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/compliance-reports.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./compliance-report-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/invoice-review.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./invoice-review-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/business-ledger.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./business-ledger-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/fee-invoice-receipts.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./fee-invoice-receipts-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/trust-principal-pilot.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./trust-principal-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/document-versions.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./document-versions-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/bank-line-matching.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./bank-line-matching-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/bank-period-closure.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./bank-period-closure-roles.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("../../supabase/changes/trust-interest-evidence.sql", import.meta.url), "utf8"));
await db.exec(await fs.readFile(new URL("./trust-interest-roles.sql", import.meta.url), "utf8"));
console.log("Passed");
}catch(e){console.error(e.message, e.detail, e.where, e.hint);process.exitCode=1} finally{await db.close()}
