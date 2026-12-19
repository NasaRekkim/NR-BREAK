param(
    [switch]$AddDefenderExclusion
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Winws = Join-Path $Root "bin\win\winws2.exe"
$Sys = Join-Path $Root "bin\win\WinDivert64.sys"

if (-not (Test-Path $Winws) -or -not (Test-Path $Sys)) {
    throw "Missing bin\win\winws2.exe or WinDivert64.sys"
}

if ($AddDefenderExclusion) {
    Add-MpPreference -ExclusionPath $Root -ErrorAction Stop
    Write-Host "Added Windows Defender exclusion: $Root"
} else {
    Write-Host "Defender exclusion skipped (pass -AddDefenderExclusion to opt in)."
}

Write-Host "Ready. Run service-install.bat or NR-BREAK.exe as Administrator."
