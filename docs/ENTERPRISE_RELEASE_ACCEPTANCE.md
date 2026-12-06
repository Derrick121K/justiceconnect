# JusticeConnect enterprise release acceptance criteria

This document defines the target, not a claim of implementation. Preserve existing identities, legal matters, role boundaries and data. Use Vercel and the dedicated JusticeConnect database. Preview tests must use fictional records.

## Product and design
- JusticeConnect: client enquiry, authorised introduction, consultation, messaging, consent, engagement, client-facing status, invoices, payments, secure file exchange, document review and requests.
- JCStudio: practice operations and specialist modules, connected to accepted mandates with explicit consent and matter membership.
- Compliance Centre: practitioner and firm verification, expiring credentials, complaints, evidence review and audit.
- Platform Administration: operational health, user/tenant access, incident management, entitlements and audit metadata; not blanket access to confidential matters.
- Desktop: feature parity with authenticated web workflows, keyboard navigation, printing, secure file handling and notifications; test the signed Windows installer independently. No local confidential-data cache.

## Specialist release matrix
Each module requires real UI, authorised server actions, tenant isolation, migrations, audit events, validation, error handling and positive/negative integration tests.
| Module | Required workflows |
| --- | --- |
| Legal finance | Matter billing, draft/approved invoice, receipts, credits, disbursements, business ledger, bank reconciliation, configurable tax and reporting |
| Trust accounting | Segregated client balances, double-entry journal, immutable posting/reversals, reconciliations, approvals, independent professional validation before activation |
| Payments | Verified gateway callback/webhooks, idempotent allocations, refunds, receipts and separate client money rules |
| HR and payroll | Employee profile, timesheets, attendance, leave, authorised payroll runs, versioned statutory deductions, payslips and approvals |
| Litigation and collections | Parties, conflicts, proceedings, deadlines, court diary, demands, debtor ledger, instalments and correspondence |
| Estates and wills | Estate inventory, executors, beneficiaries, milestone checklists, reviewed draft wills and estate packs |
| Conveyancing | Property/party data, transfers, milestones, fees, approvals and evidence |
| Property and rentals | Owners, tenants, leases, properties, charges, receipts, inspections and maintenance |
| Sectional titles | Schemes, units, owners, levies, statements, notices, governance and repairs |
| Client portal | Per-client sharing, consultation, secure messages, signed engagement, authorised documents, matter updates and invoices/payments |
| Document studio | Firm branding, logo, versioned approved templates, structured fields, review, PDF and DOCX export, audit and retention |
| Advanced features | Source-backed research, OCR, deadline extraction, human-approved drafting, automation, analytics and accessibility |

## Document references and release boundary
The supplied examples inform the visual design: clean invoice item tables, clearly identified parties and totals, optional logo/header/footer, payslip earnings and deductions, formal agreement section hierarchy, will/testament draft structure. Do not copy third-party branding or foreign legal provisions. South African legal templates and statutory payroll/tax calculations need local professional approval. No document is treated as signed merely because a file is generated. Restrict QR codes to opaque, authenticated verification references; never encode confidential details.

First vertical slice: internal matter activity report with print/PDF preview and optional local logo attachment; no permanent logo storage or document issuance yet. A production firm-brand profile must store logo in a private tenant-scoped bucket with safe raster validation, signed access and deletion controls. Print outputs containing confidential information require authorised users and explicit review.

## Production gates
- Resolve critical PostGIS advisor issue and exposed extension functions with supported ownership-aware remediation. No blind extension drop or unreviewed SQL on production.
- Verify RLS using at least two firms, two clients and role-specific users. Privileged MFA, leaked-password controls, secure sessions, rate limits, and incident response.
- No upload/download of real evidence until quarantine, malware scanning, short-lived authorisation and audit controls pass.
- Dedicated staging database and preview environment before live migration; no demo data in production. Verify Vercel secrets, backups, recovery, and deployment rollback.
- Full GitHub CI, build, authenticated workflow tests, signed Windows installer, independent penetration test and legal/POPIA review.
- No claim of superiority over Lexpro until verified module-by-module comparative acceptance testing.
