# JusticeConnect recovery requirements

The CI recovery rehearsal uses fictional data only. It creates a private logical dump within the isolated database container, restores it to a freshly initialized socket-only PostgreSQL cluster in the disposable CI container with an independent local administrator and password-free authorization role attributes and effective membership options, compares selected record fingerprints, relation ownership and core-schema RLS flags and policy definitions, and rechecks tenant separation and sensitive-MFA triggers. No source role passwords or authentication configuration are modified. The application recovery archive excludes provider GraphQL schemas, pg_graphql extension entries, their ACL metadata and identified extension-management event hooks; the REST-based application does not rely on these services. A full platform recovery must separately recreate and verify provider-managed services. Provider-specific role configuration and original membership grantors are deliberately excluded from the rehearsal; they remain separate production recovery requirements. The independent cluster rehearsal is not a hosted restore procedure. Only a non-secret result is retained. It does not restore Storage file bytes or prove a hosted recovery.

## Production gate (not yet verified)

- Assign a named backup owner and alternate. Approve RPO and RTO before live processing. Proposed baseline: daily backup (24-hour RPO target), 8-hour recovery target, subject to measured restore times and legal retention review.
- Follow the official Supabase CLI backup-and-restore instructions for the dedicated JusticeConnect project. Free-plan backups are manual; schedule the procedure on an existing authorised JMSE host rather than assuming provider automatic backups. Use the appropriate direct/session connection and pinned compatible CLI, never put database passwords into source code, terminal history or CI artifacts.
- Export database roles, schema and data as supported by the official procedure. Separately export Storage objects and a manifest of object paths, sizes and checksums. Preserve confidential encryption keys separately in an authorised encrypted recovery store. Do not export secrets in ordinary logs.
- Encrypt before off-site transfer. Restrict access and log the backup result, checksum, retention date and independent reviewer. Retention and deletion must respect legal holds, POPIA and contractual obligations.
- Restore to an isolated replacement environment, never overwrite live data for a rehearsal. Verify row counts, reconciliation totals, user access, tenant isolation, MFA enforcement, file hashes and private storage. Validate configuration, auth recovery, scanner self-tests and release gates. Rotate credentials and revoke old sessions as appropriate before any real cutover.
- Until a hosted backup and full restore including Storage bytes are independently verified, keep live trust processing and vault intake disabled and do not mark disaster recovery complete.

Official references:
- https://supabase.com/docs/guides/platform/backups
- https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore
- https://supabase.com/docs/guides/storage/management/download-objects
