param([switch]$RevokeFirstFirm, [switch]$Desktop)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$repo = (Get-Location).Path
$pilot = Join-Path $env:LOCALAPPDATA 'JMSE\JCStudio-Pilot'
$pilotSupabase = Join-Path $pilot 'supabase'
$cli = 'supabase@3.5.0'

if ($Desktop) {
  $response = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:56430/desktop/sign-in' -TimeoutSec 5
  if ($response.StatusCode -ne 200 -or $response.Content -notmatch 'Welcome back') {
    throw 'Start the dedicated local pilot in your other PowerShell window first.'
  }
  Set-Location (Join-Path $repo 'desktop')
  & npm.cmd ci --no-audit --no-fund
  if ($LASTEXITCODE -ne 0) { throw 'Desktop dependencies did not install.' }
  & npm.cmd run start -- --jcstudio-url=http://127.0.0.1:56430
  return
}

if (!$RevokeFirstFirm) {
  $listeners = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
  if ($listeners | Where-Object { $_.Port -eq 56430 }) {
    throw 'A server is already using port 56430. Stop the original pilot server with Ctrl+C before restarting.'
  }
}

if (!(Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Open Docker Desktop before running the pilot.' }
& docker info --format '{{.ServerVersion}}'
if ($LASTEXITCODE -ne 0) { throw 'Docker Desktop is not ready.' }

New-Item -ItemType Directory -Path $pilotSupabase -Force | Out-Null
$config = @'
project_id = "jcstudio-windows-pilot"
[api]
enabled = true
port = 56421
schemas = ["public", "graphql_public"]
extra_search_path = ["public", "extensions"]
[db]
port = 56422
shadow_port = 56420
major_version = 17
[db.migrations]
enabled = true
[db.seed]
enabled = false
[studio]
enabled = false
[local_smtp]
enabled = true
port = 56424
smtp_port = 56425
pop3_port = 56426
[analytics]
enabled = false
[db.pooler]
enabled = false
[edge_runtime]
enabled = false
[auth]
enabled = true
site_url = "http://127.0.0.1:56430"
enable_signup = false
'@
$configFile = Join-Path $pilotSupabase 'config.toml'
if (Test-Path $configFile) {
  if ((Get-Content -Raw $configFile) -notmatch '(?m)^project_id = "jcstudio-windows-pilot"\s*$') {
    throw 'This folder is not the dedicated pilot workspace.'
  }
}
[IO.File]::WriteAllText($configFile, $config, (New-Object System.Text.UTF8Encoding($false)))
Copy-Item -Path (Join-Path $repo 'supabase\migrations') -Destination $pilotSupabase -Recurse -Force

if (!$RevokeFirstFirm) {
  & npx.cmd --yes $cli --workdir $pilot start
  if ($LASTEXITCODE -ne 0) { throw 'The dedicated local pilot database did not start.' }
}
$statusText = (& npx.cmd --yes $cli --workdir $pilot status --output json) -join "`n"
if ($LASTEXITCODE -ne 0) { throw 'The local pilot database is not running.' }
$status = $statusText | ConvertFrom-Json
$pilotUrl = [uri]$status.API_URL
if ($pilotUrl.Scheme -ne 'http' -or $pilotUrl.Host -notin @('localhost','127.0.0.1') -or $pilotUrl.Port -ne 56421) {
  throw 'Refusing any API other than the dedicated loopback pilot.'
}
if (!$RevokeFirstFirm) {
  & npx.cmd --yes $cli --workdir $pilot migration up
  if ($LASTEXITCODE -ne 0) { throw 'The local pilot migrations did not finish.' }
}
$env:NEXT_PUBLIC_SUPABASE_URL = 'http://127.0.0.1:56421'
$env:NEXT_PUBLIC_SUPABASE_ANON_KEY = if ($status.PUBLISHABLE_KEY) { $status.PUBLISHABLE_KEY } else { $status.ANON_KEY }
$env:JCSTUDIO_PILOT_SERVICE_KEY = if ($status.SECRET_KEY) { $status.SECRET_KEY } else { $status.SERVICE_ROLE_KEY }
$env:JCSTUDIO_PILOT_HOME = $pilot
$env:CREDENTIAL_ENCRYPTION_KEY = '0' * 64
$env:NEXT_TELEMETRY_DISABLED = '1'
if (!$env:NEXT_PUBLIC_SUPABASE_ANON_KEY -or !$env:JCSTUDIO_PILOT_SERVICE_KEY) { throw 'The local keys were not provided by Supabase.' }
try {
  if (!$RevokeFirstFirm) {
    $lockHash = (Get-FileHash (Join-Path $repo 'package-lock.json') -Algorithm SHA256).Hash
    $installStamp = Join-Path $repo 'node_modules\.jcstudio-pilot-lock'
    $nextPackage = Join-Path $repo 'node_modules\next\package.json'
    if (!(Test-Path $nextPackage) -or !(Test-Path $installStamp) -or (Get-Content -Raw $installStamp).Trim() -ne $lockHash) {
      & npm.cmd ci --no-audit --no-fund
      if ($LASTEXITCODE -ne 0) { throw 'App dependencies did not install.' }
      Set-Content -LiteralPath $installStamp -Value $lockHash -Encoding ASCII
    }
    & node scripts/windows-pilot-fixtures.mjs
  } else {
    & node scripts/windows-pilot-fixtures.mjs --revoke
  }
  if ($LASTEXITCODE -ne 0) { throw 'The fictional fixture step did not finish.' }
} finally {
  Remove-Item Env:JCSTUDIO_PILOT_SERVICE_KEY -ErrorAction SilentlyContinue
}
if ($RevokeFirstFirm) { return }
Write-Host 'Open http://127.0.0.1:56430/desktop in a browser on this PC. Keep PowerShell open.'
Write-Host 'This server has fictional accounts only. Do not use the live website or enter real records.'
$devCache = Join-Path $repo '.next\dev'
if (Test-Path -LiteralPath $devCache) {
  $cacheItem = Get-Item -LiteralPath $devCache -Force
  $nextItem = Get-Item -LiteralPath (Join-Path $repo '.next') -Force
  if (($cacheItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -or ($nextItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'The dev cache is a linked folder; refusing automated cleanup.'
  }
  Remove-Item -LiteralPath $devCache -Recurse -Force
}
& npm.cmd run dev -- --webpack --hostname 127.0.0.1 --port 56430
