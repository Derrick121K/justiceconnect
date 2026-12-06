import { createRequire } from "node:module";
import { describe, expect, it } from "vitest";
import { readFile } from "node:fs/promises";

const migration = readFile(
  new URL("../supabase/migrations/20261127183352_jcstudio_and_connected_products.sql", import.meta.url),
  "utf8",
);
const aclMigration = readFile(
  new URL("../supabase/migrations/20261127183511_jcstudio_trigger_acl_hardening.sql", import.meta.url),
  "utf8",
);
const serviceWorker = readFile(new URL("../public/sw.js", import.meta.url), "utf8");
const desktopMain = readFile(new URL("../desktop/main.cjs", import.meta.url), "utf8");

describe("connected legal suite security boundaries", () => {
  it("enables row-level security for every JCStudio data table", async () => {
    const sql = (await migration).toLowerCase();
    expect((sql.match(/\$\$/g) ?? []).length).toBe(18);
    expect(sql).not.toContain("as $$$");
    for (const table of [
      "practice_matters", "practice_matter_members", "practice_matter_notes",
      "practice_tasks", "practice_events", "practice_time_entries",
      "practice_documents", "practice_invoices", "practice_invoice_items",
    ]) {
      expect(sql).toContain(`alter table public.${table} enable row level security`);
    }
  });

  it("requires an accepted active mandate and current verified qualification for conversion", async () => {
    const sql = await migration;
    expect(sql).toContain("mandate_row.engagement_status <> 'active'");
    expect(sql).toContain("'lpc_registration','candidate_registration','admission'");
    expect(sql).toContain("verification_status = 'verified'");
    expect(sql).toContain("Africa/Johannesburg");
    expect(sql).toContain("target_source_mandate_id");
    expect(sql).toContain("target_responsible_user_id");
    expect(sql).toContain("list_qualified_firm_practitioners");
  });

  it("does not allow billing-only membership to read ordinary practice matter content", async () => {
    const sql = await migration;
    expect(sql).toContain("mm.permission in ('read','edit','manage')");
    expect(sql).toContain("private.can_bill_practice_matter");
    expect(sql).toContain("studio billing roles read invoices");
    expect(sql).toContain("studio members read internal notes");
    expect(sql).toContain("firm_members_revoke_practice_access");
    expect(sql).toContain("law_firms_revoke_practice_access");
    expect(sql).toContain("grant select on public.practice_matters to authenticated;");
    expect(sql).not.toContain('create policy "studio editors update matters"');
  });

  it("records auditable metadata without serialising matter note content", async () => {
    const sql = await migration;
    expect(sql).toContain("private.audit_practice_change");
    expect(sql).toContain("'jcstudio.' || tg_table_name");
    expect(sql).toContain("jsonb_build_object('module','jcstudio','record_id',record_id)");
  });

  it("revokes public execute access from trigger-only helpers", async () => {
    const sql = await aclMigration;
    expect(sql).toContain("revoke all on function private.guard_practice_matter_update() from public, anon, authenticated;");
  });

  it("keeps authenticated pages out of the offline cache", async () => {
    const script = await serviceWorker;
    expect(script).toContain("request.mode !== \"navigate\"");
    expect(script).toContain("fetch(request).catch");
    expect(script).toContain("caches.match(OFFLINE_URL)");
    expect(script).not.toContain("cache.put");
    expect(script).not.toContain("caches.open(CACHE_NAME).then((cache) => cache.addAll");
  });

  it("hardens the desktop renderer and pins navigation to a configured HTTPS origin", async () => {
    const source = await desktopMain;
    expect(source).toContain("contextIsolation: true");
    expect(source).toContain("nodeIntegration: false");
    expect(source).toContain("sandbox: true");
    expect(source).toContain("webSecurity: true");
    expect(source).toContain('target.protocol !== "https:"');
    expect(source).toContain("isDesktopNavigation(value, trustedOrigin)");
    expect(source).toContain('webContents.on("will-redirect"');
    const {isDesktopNavigation} = createRequire(import.meta.url)("../desktop/navigation.cjs");
    const url = "https://studio.example.invalid";
    expect(isDesktopNavigation(url + "/desktop", url)).toBe(true);
    expect(isDesktopNavigation(url + "/desktop/example/matters", url)).toBe(true);
    expect(isDesktopNavigation(url + "/login?desktop=1", url)).toBe(true);
    expect(isDesktopNavigation(url + "/login", url)).toBe(false);
    expect(isDesktopNavigation(url + "/jcstudio", url)).toBe(false);
    expect(isDesktopNavigation("https://another.example.invalid/desktop", url)).toBe(false);
  });
});
