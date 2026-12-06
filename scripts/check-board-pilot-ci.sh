#!/usr/bin/env bash
# Isolated CI only; no hosted connection or credentials.
set -euo pipefail
if [[ "${CI:-}" != "true" ]]; then echo 'Use the Windows pilot launcher outside CI.' >&2; exit 1; fi
if [[ -e Fictional-board-accounts.txt || -e board-pilot-acceptance.json ]]; then exit 1; fi
export NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:57421
export NEXT_PUBLIC_JC_BOARD_PILOT=true
export JC_BOARD_SOURCE_COMMIT="$(git rev-parse HEAD)"
export CREDENTIAL_ENCRYPTION_KEY="$(node -e "console.log(require('node:crypto').randomBytes(32).toString('hex'))")"
node --input-type=module -e 'import fs from "node:fs";const p="supabase/config.toml";let s=fs.readFileSync(p,"utf8");s=s.replace("project_id = \"justiceconnect\"","project_id = \"justiceconnect-board-pilot\"").replace("port = 54321","port = 57421").replace("port = 54322","port = 57422").replace("shadow_port = 54320","shadow_port = 57420");fs.writeFileSync(p,s+"\n[studio]\nenabled = false\n[inbucket]\nenabled = false\n[analytics]\nenabled = false\n[db.pooler]\nenabled = false\n");'
supabase migration new board_pilot_candidate_features
node --input-type=module -e 'import fs from "node:fs";const paths=fs.readdirSync("supabase/migrations").filter(p=>p.endsWith("_board_pilot_candidate_features.sql"));if(paths.length!==1)throw Error("Unexpected migration file");const changes=["atomic-draft-invoices","specialist-people-registers","compliance-reports","invoice-review","business-ledger","fee-invoice-receipts","trust-principal-pilot","document-versions","bank-line-matching","bank-period-closure","trust-interest-evidence","payroll-issuance","specialist-stages","firm-document-templates","internal-signatures","platform-mfa","platform-session","sensitive-mfa","scanner-health","restricted-compliance-rpcs","unused-credential-table-grants","scanner-identity-boundary"].map(n=>fs.readFileSync("supabase/changes/"+n+".sql","utf8").replace(/^\s*(begin|commit);\s*$/gim,""));fs.writeFileSync("supabase/migrations/"+paths[0],changes.join("\n"));'
trap 'if [[ -n "${server:-}" ]]; then kill "$server" 2>/dev/null || true; fi; supabase stop --no-backup >/dev/null 2>&1 || true; rm -f Fictional-board-accounts.txt' EXIT
# Preserve actionable diagnostics while filtering credential-like log lines.
supabase start --exclude studio,imgproxy,edge-runtime,analytics,vector,pooler > /tmp/jc-board-start.log 2>&1 || {
  echo "Local Supabase start failed."
  grep -Ei 'error|failed|invalid|SQLSTATE|migration|not found|health check' /tmp/jc-board-start.log | grep -Eiv 'key|secret|password|token|credential|authorization|bearer|postgres(ql)?://' | tail -n 50 || true
  exit 1
}
supabase migration up --local
status="$(supabase status --output json)"
api="$(jq -r '.API_URL' <<< "$status")"
if [[ "$api" != "http://127.0.0.1:57421" && "$api" != "http://localhost:57421" ]]; then echo 'Unexpected local API address'; exit 1; fi
export NEXT_PUBLIC_SUPABASE_ANON_KEY="$(jq -er '.ANON_KEY' <<< "$status")"
export JC_BOARD_LOCAL_SERVICE_ROLE="$(jq -er '.SERVICE_ROLE_KEY' <<< "$status")"
echo "::add-mask::$NEXT_PUBLIC_SUPABASE_ANON_KEY"
echo "::add-mask::$JC_BOARD_LOCAL_SERVICE_ROLE"
unset status
node scripts/seed-board-pilot.mjs
unset JC_BOARD_LOCAL_SERVICE_ROLE
npm run build
npm run start -- --hostname 127.0.0.1 --port 57430 > /tmp/jc-board-server.log 2>&1 &
server=$!
# Run both gates independently and fail the job if either fails.
browser_result=0
recovery_result=0
node scripts/check-board-browser.mjs || browser_result=$?
node scripts/check-board-recovery.mjs || recovery_result=$?
echo "Browser gate exit: $browser_result; recovery gate exit: $recovery_result"
if [[ "$browser_result" != "0" || "$recovery_result" != "0" ]]; then exit 1; fi
