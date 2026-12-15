# ==============================================================================
# NR-BREAK - Experimental Opt-In Free Non-Tor SOCKS5 Proxy Finder for Spotify
# ==============================================================================
param(
    [switch]$Disable,
    [switch]$Status
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$Root = Split-Path -Parent $PSScriptRoot
$CacheDir = Join-Path $Root "_cache"
$Marker = Join-Path $CacheDir "spotify_proxy_set"
$PrefsPath = Join-Path $env:APPDATA "Spotify\prefs"
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$Q = [char]34

if ($Status) {
    if (Test-Path $PrefsPath) {
        $curLine = Get-Content $PrefsPath | Where-Object { $_ -match '^network\.proxy\.addr="([^@]+)@socks5"' } | Select-Object -First 1
        $modeLine = Get-Content $PrefsPath | Where-Object { $_ -match '^network\.proxy\.mode=(\d+)' } | Select-Object -First 1
        if ($curLine -and $modeLine -and $modeLine -match '=4' -and $curLine -match '^network\.proxy\.addr="([^@]+)@socks5"') {
            Write-Output "PROXY=$($Matches[1])"
            exit 0
        }
    }
    Write-Output "PROXY="
    exit 0
}

if (-not (Test-Path $PrefsPath)) {
    throw "Файл настроек Spotify не найден ($PrefsPath). Сначала хотя бы один раз запустите Spotify."
}

if (Get-Process -Name "Spotify" -ErrorAction SilentlyContinue) {
    throw "Закройте приложение Spotify (включая значок в трее) перед изменением прокси."
}

if ($Disable) {
    $lines = @(Get-Content $PrefsPath | Where-Object { $_ -notmatch '^network\.proxy\.(addr|mode)=' })
    $lines += "network.proxy.mode=1"
    [System.IO.File]::WriteAllLines($PrefsPath, $lines, $Utf8NoBom)
    Remove-Item -Force $Marker -ErrorAction SilentlyContinue
    Write-Host "[OK] Прокси для Spotify отключён (network.proxy.mode=1)." -ForegroundColor Green
    exit 0
}

Write-Host "[INFO] Загрузка списка публичных SOCKS5-прокси..." -ForegroundColor Cyan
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
        $r3 = & curl.exe -s -o NUL -w "%{http_code}" --socks5-hostname $px --max-time 3 "https://login5.spotify.com"
        if ($r2 -eq "200" -and ($r3 -eq "200" -or $r3 -eq "404")) {
            $Chosen = $px
            break
        }
    }
}

if (-not $Chosen) {
    throw "Не удалось найти прокси, пропускающий все сервисы Spotify (apresolve/open/login5)."
}

$lines = @(Get-Content $PrefsPath | Where-Object { $_ -notmatch '^network\.proxy\.(addr|mode)=' })
$lines += "network.proxy.mode=4"
$lines += ("network.proxy.addr=" + $Q + $Chosen + "@socks5" + $Q)
[System.IO.File]::WriteAllLines($PrefsPath, $lines, $Utf8NoBom)

New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
Set-Content -Path $Marker -Value $Chosen -Encoding ASCII

Write-Host "[OK] Найден и прописан прокси для Spotify: $Chosen" -ForegroundColor Green
Write-Output "PROXY=$Chosen"
