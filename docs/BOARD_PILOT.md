# Board presentation pilot — 7 December 2026

**Status:** Candidate for a controlled presentation with fictional data. Not a commercial or real-client production release.

## Start on the Windows presentation PC

Prerequisites: Git, Node.js 22+, npm, Docker Desktop running. The launcher and CI use pinned Supabase CLI 2.84.2 for the existing TOML configuration (the first run downloads the CLI if needed). No hosted Supabase connection, paid plan or production credentials are required.

    git fetch origin
    git switch feature/private-vault-calendar-release
    git pull --ff-only
    powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\start-board-pilot.ps1

The launcher creates a new committed-source-only archive under the current user's LocalAppData at JMSE\JusticeConnect-BoardPilot. It refuses an existing directory, existing pilot Docker resources or nonempty Auth database. Supabase CLI generates a local migration for four candidate changes; the original checkout and hosted database are untouched. Application binds to loopback (57430); local API uses port 57421. Keep Docker ports protected by the host firewall. The fixture seeder keeps the local service-role credential in process memory and never saves it to the app environment. Keep the terminal open and open http://127.0.0.1:57430/board-demo.

Only present once board-pilot-acceptance.json and board-browser-acceptance.json exist and the production-mode Next.js server starts. Read Fictional-board-accounts.txt privately, not on a projected screen. The two JSON reports record actual Auth/API checks and signed-in Chromium smoke checks. They do not certify full workflow or regulatory acceptance. The separate Board pilot acceptance GitHub workflow also runs these checks in a disposable local stack.

If a step fails, inspect the error rather than deleting data, resetting the existing stack or linking a hosted project. No existing database is reset by the launcher. To restart a successful pilot, enter its dedicated directory, start its local Supabase stack, then run npm run start -- --hostname 127.0.0.1 --port 57430. Do not re-run the seeder.

## Presentation sequence

1. Public JusticeConnect directory — fictional practitioner profiles.
2. Fictional Client A — enquiry and complaint tracking.
3. Fictional Firm A owner — matter, task, diary, time, specialist record, approved billing draft, document editor, HR and draft payroll.
4. Fictional Firm A reviewer — independent review.
5. Fictional Employee A — own record, attendance and leave requests.
6. Fictional Compliance Reviewer — verification and complaint investigation.
7. Fictional Platform Administrator — aggregate counts and audit metadata.
8. Fictional Firm B — different matter records; Firm A confidential matter and HR data inaccessible.

Sign out between identities. Do not project credentials or copy real records into this pilot.

## Windows application demonstration

The unpackaged Electron shell can connect to the local pilot without relaxing public HTTPS requirements. In another PowerShell terminal:

    Set-Location (Join-Path $env:LOCALAPPDATA 'JMSE\JusticeConnect-BoardPilot\desktop')
    npm ci --no-audit --no-fund
    $env:JCSTUDIO_URL = 'http://127.0.0.1:57430/jcstudio'
    npm start

The unsigned installer is a development artifact only; do not distribute it as a verified JMSE product.

## Release gates

Before commercial release: complete invoice issuance, trust accounting/reconciliation, verified payment flows, mandate signing, permanent branding, payroll statutory review, full specialist workflow acceptance, scanner activation, provider security findings, privileged MFA and compromised-password protection, signed Windows distribution, backup/restore, POPIA and independent professional review. Candidate database changes require reviewed hosted migrations and staging acceptance. The personal hosting plan must not be used for commercial client demonstrations or service. No paid plan is activated by these scripts.
