# ==============================================================================
# NR-BREAK - Automatic Free Non-Tor SOCKS5 Proxy Finder for Spotify
# ==============================================================================
param(
    [switch]$Disable,
    [switch]$IfNeeded
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$PrefsPath = Join-Path $env:APPDATA "Spotify\prefs"
if (-not (Test-Path $PrefsPath)) {
    if ($IfNeeded) { exit 0 }
    throw "Файл настроек Spotify не найден ($PrefsPath). Сначала хотя бы один раз запустите Spotify."
}

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$Q = [char]34

if ($IfNeeded) {
    $curLine = Get-Content $PrefsPath | Where-Object { $_ -match '^network\.proxy\.addr="([^@]+)@socks5"' } | Select-Object -First 1
    if ($curLine -and $curLine -match '^network\.proxy\.addr="([^@]+)@socks5"') {
        $curPx = $Matches[1]
        $chk = & curl.exe -s -o NUL -w "%{http_code}" --socks5-hostname $curPx --max-time 2 "https://apresolve.spotify.com/?type=accesspoint"
        if ($chk -eq "200") {
            Write-Output "PROXY=$curPx"
            exit 0
        }
    }
}

if ($Disable) {
    Get-Process Spotify -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 500
    $lines = @(Get-Content $PrefsPath | Where-Object { $_ -notmatch '^network\.proxy\.(addr|mode)=' })
    $lines += "network.proxy.mode=1"
    [System.IO.File]::WriteAllLines($PrefsPath, $lines, $Utf8NoBom)
    Write-Host "[OK] Прокси для Spotify отключён (network.proxy.mode=1)." -ForegroundColor Green
    exit 0
}

Write-Host "[INFO] Загрузка списка бесплатных SOCKS5-прокси..." -ForegroundColor Cyan
$Sources = @(
    "https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/socks5.txt",
    "https://raw.githubusercontent.com/TheSpeedX/PROXY-List/master/socks5.txt"
)

$Candidates = New-Object System.Collections.Generic.List[string]
foreach ($url in $Sources) {
    $raw = & curl.exe -sL --max-time 8 $url
    if ($raw) {
        foreach ($line in ($raw -split "\r?\n")) {
            $t = $line.Trim()
            if ($t -match '^\d+\.\d+\.\d+\.\d+:\d+$' -and -not $Candidates.Contains($t)) {
                $Candidates.Add($t)
            }
            if ($Candidates.Count -ge 60) { break }
        }
    }
    if ($Candidates.Count -ge 30) { break }
}

if ($Candidates.Count -eq 0) {
    throw "Не удалось загрузить список прокси с GitHub."
}

Write-Host "[INFO] Проверка прокси на доступность Spotify ($($Candidates.Count) шт.)..." -ForegroundColor Cyan
$Chosen = ""
foreach ($px in $Candidates) {
    $r1 = & curl.exe -s -o NUL -w "%{http_code}" --socks5-hostname $px --max-time 2 "https://apresolve.spotify.com/?type=accesspoint"
    if ($r1 -eq "200") {
        $r2 = & curl.exe -s -o NUL -w "%{http_code}" --socks5-hostname $px --max-time 3 "https://open.spotify.com"
        if ($r2 -eq "200") {
            $Chosen = $px
            break
        }
    }
}

if (-not $Chosen) {
    throw "Не удалось найти живой прокси для Spotify. Повторите попытку через минуту."
}

Get-Process Spotify -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 600

$lines = @(Get-Content $PrefsPath | Where-Object { $_ -notmatch '^network\.proxy\.(addr|mode)=' })
$lines += "network.proxy.mode=4"
$lines += ("network.proxy.addr=" + $Q + $Chosen + "@socks5" + $Q)
[System.IO.File]::WriteAllLines($PrefsPath, $lines, $Utf8NoBom)

Write-Host "[OK] Найден и прописан прокси для Spotify: $Chosen" -ForegroundColor Green
Write-Output "PROXY=$Chosen"
