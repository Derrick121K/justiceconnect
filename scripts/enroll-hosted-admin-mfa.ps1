[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Push-Location $Root
try {
    if (!(Test-Path 'node_modules/@supabase/supabase-js/package.json')) {
        & npm.cmd ci --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { throw 'Dependency installation failed.' }
    }
    $env:JC_MFA_ANON_KEY = Read-Host 'JusticeConnect publishable or legacy anon key (NOT service role)'
    $Password = Read-Host 'Password for derrick@jmsekapaholdings.co.za' -AsSecureString
    $Ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password)
    try {
        $env:JC_MFA_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($Ptr)
        & node scripts/enroll-hosted-admin-mfa.mjs
        if ($LASTEXITCODE -ne 0) { throw 'MFA enrollment or verification failed.' }
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($Ptr)
        Remove-Item Env:JC_MFA_PASSWORD -ErrorAction SilentlyContinue
        $Password.Dispose()
    }
} finally {
    Remove-Item Env:JC_MFA_ANON_KEY -ErrorAction SilentlyContinue
    Pop-Location
}
