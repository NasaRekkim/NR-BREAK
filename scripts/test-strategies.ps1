param(
    [string]$LogFile = ""
)

$ErrorActionPreference = "SilentlyContinue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$Targets = @(
    @{ Name = "YouTube"; Url = "https://www.youtube.com"; MinBytes = 50000; Category = "Media" },
    @{ Name = "googlevideo"; Url = "https://redirector.googlevideo.com/report_mapping"; MinBytes = 10; Category = "Media" },
    @{ Name = "Discord App"; Url = "https://discord.com/app"; MinBytes = 10000; Category = "VoIP / Chat" },
    @{ Name = "Discord API"; Url = "https://discord.com/api/v10/gateway"; MinBytes = 20; Category = "VoIP / Chat" },
    @{ Name = "Spotify Web"; Url = "https://open.spotify.com"; MinBytes = 10000; Category = "Music" },
    @{ Name = "Spotify CDN"; Url = "https://audio-ak-spotify-com.akamaized.net"; MinBytes = 0; Category = "Music"; AcceptCodes = @("200", "403", "404") },
    @{ Name = "Twitch"; Url = "https://www.twitch.tv"; MinBytes = 10000; Category = "Stream" },
    @{ Name = "Steam Community"; Url = "https://steamcommunity.com"; MinBytes = 10000; Category = "Gaming" },
    @{ Name = "PUBG API"; Url = "https://api.pubg.com"; MinBytes = 10; Category = "Gaming"; AcceptCodes = @("200", "401", "403", "404") },
    @{ Name = "Vivox Voice"; Url = "https://vivox.com"; MinBytes = 0; Category = "VoIP / Chat"; AcceptCodes = @("200", "301", "302") },
    @{ Name = "X (Twitter)"; Url = "https://x.com"; MinBytes = 10000; Category = "Social" },
    @{ Name = "Rutracker"; Url = "https://rutracker.org/forum/index.php"; MinBytes = 10000; Category = "Tracker" }
)

$LogLines = New-Object System.Collections.Generic.List[string]

function Write-CheckLine {
    param([string]$Text, [string]$Color = "")
    if ($Color) {
        Write-Host $Text -ForegroundColor $Color
    } else {
        Write-Host $Text
    }
    $LogLines.Add($Text)
}

Write-CheckLine "=========================================================="
Write-CheckLine "          NR-BREAK Connectivity & DPI Check        "
Write-CheckLine "=========================================================="
Write-CheckLine ""

$Passed = 0
$Total = $Targets.Count

foreach ($t in $Targets) {
    $out = & curl.exe -s -o NUL -w "%{http_code}|%{size_download}|%{time_total}|%{speed_download}" --max-time 6 $t.Url
    $parts = @()
    if ($out) { $parts = $out -split "\|" }

    $code = if ($parts.Count -ge 1 -and $parts[0]) { $parts[0] } else { "000" }
    $size = if ($parts.Count -ge 2 -and $parts[1] -match '^\d+$') { [int64]$parts[1] } else { 0 }
    $time = if ($parts.Count -ge 3 -and $parts[2]) { $parts[2] } else { "0" }
    $speedVal = 0.0
    if ($parts.Count -ge 4) { [void][double]::TryParse($parts[3], [System.Globalization.NumberStyles]::Any, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$speedVal) }
    $speedKb = [math]::Round($speedVal / 1024, 1)

    $isOk = $false
    if ($t.ContainsKey("AcceptCodes")) {
        $isOk = ($t.AcceptCodes -contains $code)
    } else {
        $isOk = ($code -ge "200" -and $code -lt "400" -and $size -ge $t.MinBytes)
    }

    if ($isOk) {
        $Passed++
        Write-CheckLine ("[OK]   {0,-16} HTTP {1,-3} | {2,8} B | {3,5} s | {4,7} KB/s" -f $t.Name, $code, $size, $time, $speedKb) "Green"
    } else {
        Write-CheckLine ("[FAIL] {0,-16} HTTP {1,-3} | {2,8} B | {3,5} s | {4,7} KB/s" -f $t.Name, $code, $size, $time, $speedKb) "Red"
    }
}

Write-CheckLine ""
Write-CheckLine ("Summary: {0}/{1} services accessible without DPI blocks." -f $Passed, $Total) (if ($Passed -ge ($Total - 2)) { "Green" } else { "Yellow" })
Write-CheckLine "=========================================================="

if ($LogFile) {
    $LogParent = Split-Path -Parent $LogFile
    if ($LogParent -and -not (Test-Path $LogParent)) {
        New-Item -ItemType Directory -Force -Path $LogParent | Out-Null
    }
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::AppendAllLines($LogFile, $LogLines, $Utf8NoBom)
}

