$ErrorActionPreference = "Stop"
$fixture = Join-Path ([System.IO.Path]::GetTempPath()) ("nr-break-proxy-test-" + [guid]::NewGuid().ToString("N"))
$oldAppData = $env:APPDATA
$oldLocalAppData = $env:LOCALAPPDATA
try {
    $env:APPDATA = Join-Path $fixture "appdata"
    $env:LOCALAPPDATA = Join-Path $fixture "local"
    $scripts = Join-Path $fixture "scripts"
    $spotify = Join-Path $env:APPDATA "Spotify"
    New-Item -ItemType Directory -Force -Path $scripts, $spotify, $env:LOCALAPPDATA | Out-Null
    $script = Join-Path $scripts "spotify-proxy.ps1"
    Copy-Item (Join-Path $PSScriptRoot "..\scripts\spotify-proxy.ps1") $script
    $prefs = Join-Path $spotify "prefs"
    $original = @("app.autostart=false", "network.proxy.mode=1")
    [System.IO.File]::WriteAllLines($prefs, $original)
    foreach ($candidate in @("", "invalid", "localhost:0", "localhost:65536")) {
        $rejected = $false
        try {
            & $script -CustomProxy $candidate
        } catch {
            $rejected = $true
        }
        if (-not $rejected) { throw "Invalid proxy was accepted: $candidate" }
        if (((Get-Content $prefs) -join "|") -ne ($original -join "|")) {
            throw "Rejected proxy changed the preferences"
        }
    }
    & $script -CustomProxy "localhost:1080"
    if (-not ((Get-Content $prefs) -contains 'network.proxy.addr="localhost:1080@socks5"')) {
        throw "Trusted test proxy was not saved"
    }
    & $script -Disable
    if (((Get-Content $prefs) -join "|") -ne ($original -join "|")) {
        throw "Original preferences were not restored"
    }
    Write-Host "[PASS] Proxy validation and restore"
} finally {
    $env:APPDATA = $oldAppData
    $env:LOCALAPPDATA = $oldLocalAppData
    Remove-Item -Recurse -Force $fixture -ErrorAction SilentlyContinue
}
