# Credential-free preflight on an authorised Windows Docker host.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$Image = 'jcstudio-scanner-check:local'
$Volume = 'jcstudio-scanner-preflight'
$Mount = $Volume + ':/var/lib/clamav'
$Evidence = Join-Path $env:LOCALAPPDATA 'JMSE\JCStudio-Scanner\preflight.json'
function Invoke-Docker {
    param([string[]]$Arguments)
    & docker @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Docker operation failed (exit $LASTEXITCODE). No scanner acceptance recorded." }
}
$Directory = Split-Path -Parent $Evidence
New-Item -ItemType Directory -Path $Directory -Force | Out-Null
if (Test-Path -LiteralPath $Evidence) { Remove-Item -LiteralPath $Evidence -Force }
Get-Command docker -ErrorAction Stop | Out-Null
$OS = (& docker info --format '{{.OSType}}' | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $OS -ne 'linux') { throw 'Linux Docker engine required.' }
Invoke-Docker -Arguments @('build','--tag',$Image,$PSScriptRoot)
Invoke-Docker -Arguments @('volume','create',$Volume)
# Preserve updater cooldown metadata. Stop on 403/429, never bypass restrictions.
Invoke-Docker -Arguments @('run','--rm','-v',$Mount,'--entrypoint','freshclam',$Image,'--stdout')
$Output = & docker run --rm --network none --read-only --cap-drop ALL --security-opt no-new-privileges --tmpfs '/tmp:size=128m,mode=1777' -v ($Mount + ':ro') $Image python3 -B /opt/jcstudio/worker.py --self-test
$ExitCode = $LASTEXITCODE
$Output | Write-Output
if ($ExitCode -ne 0 -or -not ($Output -contains 'PASS real ClamAV clean and EICAR self-test; signature age enforced')) {
    throw 'Scanner engine acceptance failed. Do not register a live scanner.'
}
$ImageId = (& docker image inspect --format '{{.Id}}' $Image | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $ImageId -notmatch '^sha256:[0-9a-f]{64}$') { throw 'Cannot establish scanner image identity.' }
$WorkerHash = (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot 'worker.py') -Algorithm SHA256).Hash.ToLowerInvariant()
[ordered]@{
    checkedAt = [DateTime]::UtcNow.ToString('o')
    imageId = $ImageId
    workerSha256 = $WorkerHash
    result = 'passed'
    scope = 'credential-free real engine self-test only'
    checks = @('Official signature update','Benign input accepted','Harmless EICAR fixture detected','Signature age enforced','Offline isolated scan')
    notVerified = @('Hosted scanner account','Authenticated document queue','Continuous service availability','Storage quarantine and tenant isolation','Production intake')
} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $Evidence -Encoding UTF8
Write-Host "PASS: scanner preflight evidence: $Evidence"
Write-Host 'Do not enable live document intake. Queue integration acceptance is still required.'
