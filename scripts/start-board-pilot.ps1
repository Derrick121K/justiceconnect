[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$Target = Join-Path $env:LOCALAPPDATA 'JMSE\JusticeConnect-BoardPilot'
$Api = 'http://127.0.0.1:57421'
$App = 'http://127.0.0.1:57430'
function Run-Checked {
    param([string]$Command,[string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed (exit $LASTEXITCODE)." }
}
$Root = (& git rev-parse --show-toplevel).Trim()
if ($LASTEXITCODE -ne 0 -or !$Root) { throw 'Run from the JusticeConnect Git checkout.' }
$Commit = (& git -C $Root rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $Commit -notmatch '^[0-9a-f]{40}$') { throw 'Cannot identify source commit.' }
if (Test-Path $Target) { throw "Pilot directory already exists: $Target. Refusing to overwrite." }
$null = Get-Command node -ErrorAction Stop
$null = Get-Command npm.cmd -ErrorAction Stop
$null = Get-Command docker -ErrorAction Stop
Run-Checked docker @('info','--format','{{.ServerVersion}}')
$Existing = & docker ps -a --format '{{.Names}}'
if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect Docker.' }
if ($Existing -match 'justiceconnect-board-pilot') { throw 'Board pilot Docker resources already exist. Refusing to reuse them.' }
# Download the official pinned Windows CLI directly. Avoid npm/npx shim failures.
$Architecture = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
switch ($Architecture) {
    'AMD64' { $Asset = 'supabase_windows_amd64.tar.gz'; $Digest = '617b37d756d3a6457ac63f60372ce85a816112350f97ebda711fddb4002b346c' }
    'ARM64' { $Asset = 'supabase_windows_arm64.tar.gz'; $Digest = '4e74271ce888f354e5a96ee92b96d5c9b7af7479c337ed8b5d58389bc503fbb2' }
    default { throw "Unsupported Windows architecture: $Architecture" }
}
$null = Get-Command tar.exe -ErrorAction Stop
$CliHome = Join-Path $env:LOCALAPPDATA "JMSE\Tools\Supabase-2.84.2-$Architecture"
$Cli = Join-Path $CliHome 'supabase.exe'
$CliArchive = Join-Path $CliHome $Asset
New-Item -ItemType Directory -Path $CliHome -Force | Out-Null
if (!(Test-Path -LiteralPath $CliArchive) -or (Get-FileHash -LiteralPath $CliArchive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Digest) {
    Write-Host 'Downloading pinned Supabase CLI 2.84.2 from the official GitHub release.'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/supabase/cli/releases/download/v2.84.2/$Asset" -OutFile $CliArchive
}
if ((Get-FileHash -LiteralPath $CliArchive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $Digest) {
    throw 'Supabase CLI archive checksum mismatch. Refusing to execute.'
}
Run-Checked tar.exe @('-xzf',$CliArchive,'-C',$CliHome,'supabase.exe')
if (!(Test-Path -LiteralPath $Cli -PathType Leaf)) { throw 'Supabase CLI executable missing from verified archive.' }
function Invoke-Supabase {
    param([string[]]$Arguments)
    & $Cli @Arguments
    if ($LASTEXITCODE -ne 0) { throw 'Pinned Supabase CLI failed. No hosted project is used.' }
}
Invoke-Supabase @('--version')
New-Item -ItemType Directory -Path $Target | Out-Null
$Archive = Join-Path $Target 'source.zip'
Run-Checked git @('-C',$Root,'archive','--format=zip',"--output=$Archive",$Commit)
Expand-Archive -LiteralPath $Archive -DestinationPath $Target
Remove-Item -LiteralPath $Archive
Push-Location $Target
try {
    $Config = Get-Content 'supabase/config.toml' -Raw
    $Config = $Config.Replace('project_id = "justiceconnect"','project_id = "justiceconnect-board-pilot"').Replace('port = 54321','port = 57421').Replace('port = 54322','port = 57422').Replace('shadow_port = 54320','shadow_port = 57420')
    if ($Config -notmatch 'project_id = "justiceconnect-board-pilot"') { throw 'Unexpected Supabase configuration.' }
    $Config += [Environment]::NewLine + (@('[studio]','enabled = false','[inbucket]','enabled = false','[analytics]','enabled = false','[db.pooler]','enabled = false') -join [Environment]::NewLine)
    [IO.File]::WriteAllText((Join-Path $Target 'supabase\config.toml'),$Config,[Text.UTF8Encoding]::new($false))
    Invoke-Supabase @('--version')
    $Before = @(Get-ChildItem 'supabase/migrations' -Filter '*.sql' | Select-Object -ExpandProperty Name)
    Invoke-Supabase @('migration','new','board_pilot_candidate_features')
    $New = @(Get-ChildItem 'supabase/migrations' -Filter '*.sql' | Where-Object { $_.Name -notin $Before })
    if ($New.Count -ne 1) { throw 'Expected exactly one generated local migration.' }
    $Parts = @('atomic-draft-invoices.sql','specialist-people-registers.sql','compliance-reports.sql','invoice-review.sql','business-ledger.sql','fee-invoice-receipts.sql','trust-principal-pilot.sql','document-versions.sql','bank-line-matching.sql','bank-period-closure.sql','trust-interest-evidence.sql','payroll-issuance.sql','specialist-stages.sql','firm-document-templates.sql','internal-signatures.sql','platform-mfa.sql','platform-session.sql','sensitive-mfa.sql','scanner-health.sql','restricted-compliance-rpcs.sql','unused-credential-table-grants.sql','scanner-identity-boundary.sql')
    $Migration = ($Parts | ForEach-Object { (Get-Content (Join-Path 'supabase/changes' $_) -Raw) -replace '(?im)^\s*(begin|commit);\s*$', '' }) -join [Environment]::NewLine
    [IO.File]::WriteAllText($New[0].FullName,$Migration,[Text.UTF8Encoding]::new($false))
    Run-Checked npm.cmd @('ci','--no-audit','--no-fund')
    Invoke-Supabase @('start','--exclude','studio,imgproxy,edge-runtime,analytics,vector,pooler')
    Invoke-Supabase @('migration','up','--local')
    $Status = (& $Cli status --output json | Out-String) | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0 -or $Status.API_URL -notin @($Api,'http://localhost:57421') -or !$Status.ANON_KEY -or !$Status.SERVICE_ROLE_KEY) { throw 'Local stack verification failed.' }
    $Key = (& node -e "console.log(require('node:crypto').randomBytes(32).toString('hex'))").Trim()
    if ($Key -notmatch '^[a-f0-9]{64}$') { throw 'Could not generate a local encryption key.' }
    $env:NEXT_PUBLIC_SUPABASE_URL = $Api
    $env:NEXT_PUBLIC_SUPABASE_ANON_KEY = $Status.ANON_KEY
    $env:CREDENTIAL_ENCRYPTION_KEY = $Key
    $env:NEXT_PUBLIC_JC_BOARD_PILOT = 'true'
    $env:JC_BOARD_LOCAL_SERVICE_ROLE = $Status.SERVICE_ROLE_KEY
    $env:JC_BOARD_SOURCE_COMMIT = $Commit
    try { Run-Checked node @('scripts/seed-board-pilot.mjs') }
    finally { Remove-Item Env:JC_BOARD_LOCAL_SERVICE_ROLE -ErrorAction SilentlyContinue }
    $EnvLines = @("NEXT_PUBLIC_SUPABASE_URL=$Api","NEXT_PUBLIC_SUPABASE_ANON_KEY=$($Status.ANON_KEY)","CREDENTIAL_ENCRYPTION_KEY=$Key","NEXT_PUBLIC_JC_BOARD_PILOT=true")
    [IO.File]::WriteAllLines((Join-Path $Target '.env.local'),$EnvLines,[Text.UTF8Encoding]::new($false))
    Run-Checked npm.cmd @('run','build')
    Run-Checked npx.cmd @('playwright','install','chromium')
    $Server = Start-Process -FilePath 'cmd.exe' -ArgumentList @('/d','/c','npm.cmd run start -- --hostname 127.0.0.1 --port 57430') -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $Target 'board-server.log') -RedirectStandardError (Join-Path $Target 'board-server-error.log')
    try { Run-Checked node @('scripts/check-board-browser.mjs') }
    finally { if (!$Server.HasExited) { & taskkill.exe /PID $Server.Id /T /F | Out-Null } }
    Write-Host "Fictional account credentials: $Target\Fictional-board-accounts.txt"
    Write-Host "Acceptance evidence: $Target\board-pilot-acceptance.json and board-browser-acceptance.json"
    Write-Host "Open $App/board-demo in your browser. Keep this terminal open."
    Run-Checked npm.cmd @('run','start','--','--hostname','127.0.0.1','--port','57430')
} finally {
    Remove-Item Env:JC_BOARD_LOCAL_SERVICE_ROLE -ErrorAction SilentlyContinue
    Pop-Location
}
