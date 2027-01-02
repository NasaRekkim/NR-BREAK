# ==============================================================================
# NR-BREAK v2.0 - Reproducible Field Benchmark & Telemetry Runner (Local Only)
# Measures service resource usage and HTTP/TLS reachability separately from
# manual voice/video/game checks. Saves JSON + Markdown reports under logs/.
# ==============================================================================
param(
    [int]$Rounds = 3,
    [string]$Label = "nr-break"
)

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$Root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "process-identity.ps1")
$LogsDir = Join-Path $Root "logs"
New-Item -ItemType Directory -Force -Path $LogsDir | Out-Null
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$Version = if (Test-Path (Join-Path $Root "VERSION")) { (Get-Content (Join-Path $Root "VERSION") -Raw).Trim() } else { "unknown" }
$Svc = Get-Service -Name "win-dpi-bypass" -ErrorAction SilentlyContinue
$SvcStatus = if ($Svc) { $Svc.Status.ToString() } else { "Missing" }
$WinwsProc = Get-NrOwnProcesses -OwnerRoot $Root -Names @("winws2") | Select-Object -First 1
$MemMb = if ($WinwsProc) { [math]::Round($WinwsProc.WorkingSet64 / 1MB, 2) } else { 0 }
$CpuSec = if ($WinwsProc) { [math]::Round($WinwsProc.CPU, 2) } else { 0 }

$Targets = @(
    @{ Name = "YouTube"; Url = "https://www.youtube.com"; Expect = "200|301|302" },
    @{ Name = "Discord API"; Url = "https://discord.com/api/v10/gateway"; Expect = "200" },
    @{ Name = "Twitch"; Url = "https://www.twitch.tv"; Expect = "200|301|302" },
    @{ Name = "Steam"; Url = "https://steamcommunity.com"; Expect = "200|301|302" },
    @{ Name = "Hunt Web"; Url = "https://www.huntshowdown.com"; Expect = "200|301|302" },
    @{ Name = "Crytek Web"; Url = "https://www.crytek.com"; Expect = "200|301|302" },
    @{ Name = "HuggingFace"; Url = "https://huggingface.co"; Expect = "200|301|302" },
    @{ Name = "X"; Url = "https://x.com"; Expect = "200|301|302" },
    @{ Name = "Rutracker"; Url = "https://rutracker.org"; Expect = "200|301|302" },
    @{ Name = "Speedtest"; Url = "https://www.speedtest.net"; Expect = "200|301|302" },
    @{ Name = "Catbox"; Url = "https://catbox.moe"; Expect = "200|301|302" }
)

Write-Host "[INFO] Running NR-BREAK benchmark ($Label, v$Version, $Rounds rounds)..." -ForegroundColor Cyan
$Results = New-Object System.Collections.Generic.List[object]

foreach ($t in $Targets) {
    $times = New-Object System.Collections.Generic.List[double]
    $okCount = 0
    $lastCode = "000"
    for ($r = 1; $r -le $Rounds; $r++) {
        $raw = & curl.exe -s -o NUL -w "%{http_code}|%{time_total}" --max-time 6 $t.Url
        if ($raw -and $raw.Contains("|")) {
            $parts = $raw.Split("|")
            $lastCode = $parts[0]
            $sec = 0.0
            if ([double]::TryParse($parts[1], [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$sec)) {
                $times.Add([math]::Round($sec * 1000.0, 1))
            }
            if ($lastCode -match "^($($t.Expect))$") {
                $okCount++
            }
        }
    }
    $avgMs = if ($times.Count -gt 0) { [math]::Round(($times | Measure-Object -Average).Average, 1) } else { 0 }
    $Results.Add([PSCustomObject]@{
        Name      = $t.Name
        Url       = $t.Url
        Success   = "$okCount/$Rounds"
        LastCode  = $lastCode
        AvgMs     = $avgMs
    })
    Write-Host ("  {0,-14} {1,-5} HTTP={2,-3} avg={3} ms" -f $t.Name, "$okCount/$Rounds", $lastCode, $avgMs)
}

$TorStatus = "inactive"
$TorMs = 0
$torRaw = & curl.exe --socks5-hostname 127.0.0.1:9050 -s -o NUL -w "%{http_code}|%{time_total}" --max-time 6 "https://api.telegram.org" 2>$null
if ($torRaw -and $torRaw -match "^(200|301|302)\|") {
    $TorStatus = "ready"
    $p = $torRaw.Split("|")
    $s = 0.0
    if ([double]::TryParse($p[1], [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$s)) {
        $TorMs = [math]::Round($s * 1000.0, 1)
    }
}

$Stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$ReportObj = [PSCustomObject]@{
    label           = $Label
    timestamp_utc   = (Get-Date).ToUniversalTime().ToString("o")
    nr_break_ver    = $Version
    os              = [System.Environment]::OSVersion.VersionString
    service_status  = $SvcStatus
    winws2_mem_mb   = $MemMb
    winws2_cpu_sec  = $CpuSec
    tor_gateway     = @{ status = $TorStatus; telegram_api_ms = $TorMs }
    note            = "Automated HTTP/TLS reachability only; verify YouTube playback, Discord voice, and Hunt matchmaking manually."
    targets         = $Results
}

$JsonPath = Join-Path $LogsDir "benchmark-$Label-$Stamp.json"
$MdPath = Join-Path $LogsDir "benchmark-$Label-$Stamp.md"
[System.IO.File]::WriteAllText($JsonPath, ($ReportObj | ConvertTo-Json -Depth 5), $Utf8NoBom)

$BT = [char]96
$Md = New-Object System.Collections.Generic.List[string]
$Md.Add("# NR-BREAK Field Benchmark ($Label)")
$Md.Add("")
$Md.Add("- **Date (UTC):** $($ReportObj.timestamp_utc)")
$Md.Add("- **Version:** ${BT}v$Version${BT} | **Service:** ${BT}$SvcStatus${BT} | **winws2 RAM:** ${BT}$MemMb MB${BT} | **CPU:** ${BT}$CpuSec s${BT}")
$Md.Add("- **Tor Gateway (${BT}127.0.0.1:9050${BT}):** ${BT}$TorStatus${BT} (${BT}$TorMs ms${BT} to ${BT}api.telegram.org${BT})")
$Md.Add("")
$Md.Add("> Note: Table below measures HTTP/TLS reachability only. Record manual checks for YouTube 4K playback, Discord WebRTC voice, and Hunt: Showdown CryCloud login separately.")
$Md.Add("")
$Md.Add("| Target | Pass | Last HTTP | Avg Latency (ms) |")
$Md.Add("| :--- | :---: | :---: | :---: |")
foreach ($row in $Results) {
    $Md.Add("| $($row.Name) | $($row.Success) | $($row.LastCode) | $($row.AvgMs) |")
}
[System.IO.File]::WriteAllLines($MdPath, $Md, $Utf8NoBom)

Write-Host ""
Write-Host "[OK] Benchmark JSON : $JsonPath" -ForegroundColor Green
Write-Host "[OK] Benchmark MD   : $MdPath" -ForegroundColor Green
