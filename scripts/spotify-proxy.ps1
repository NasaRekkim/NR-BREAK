# ==============================================================================
# NR-BREAK - Experimental Opt-In SOCKS5 Proxy Helper for Spotify (v1.4.0+)
# Supports trusted user-specified proxy (-CustomProxy) or public SOCKS5 search.
# Backs up original network.proxy.* prefs and restores them on -Disable.
# ==============================================================================
param(
    [switch]$Disable,
    [switch]$Status,
    [string]$CustomProxy = ""
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$Root = Split-Path -Parent $PSScriptRoot
$OldMarker = Join-Path (Join-Path $Root "_cache") "spotify_proxy_set"
$StateDir = Join-Path $env:LOCALAPPDATA "NR-BREAK"
$Marker = Join-Path $StateDir "spotify_proxy_set"
$BackupFile = Join-Path $StateDir "spotify_proxy_backup.txt"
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
    if (Test-Path $BackupFile) {
        $origLines = @(Get-Content $BackupFile -Encoding UTF8 | Where-Object { $_.Trim() -ne "" })
        if ($origLines.Count -gt 0) {
            $lines += $origLines
        }
        Remove-Item -Force $BackupFile -ErrorAction SilentlyContinue
        Write-Host "[OK] Восстановлены исходные настройки прокси Spotify из бэкапа." -ForegroundColor Green
    } else {
        $lines += "network.proxy.mode=1"
        Write-Host "[OK] Прокси для Spotify отключён (network.proxy.mode=1)." -ForegroundColor Green
    }
    [System.IO.File]::WriteAllLines($PrefsPath, $lines, $Utf8NoBom)
    Remove-Item -Force $Marker -ErrorAction SilentlyContinue
    Remove-Item -Force $OldMarker -ErrorAction SilentlyContinue
    exit 0
}

$Chosen = ""
if ($CustomProxy -and $CustomProxy.Trim() -ne "") {
    $cp = $CustomProxy.Trim()
    if ($cp -notmatch '^[a-zA-Z0-9\.\-]+:\d+$') {
        throw "Неверный формат прокси '$cp'. Ожидается host:port (например 127.0.0.1:1080)."
    }
    $Chosen = $cp
    Write-Host "[INFO] Используется доверенный пользовательский SOCKS5: $Chosen" -ForegroundColor Cyan
} else {
    Write-Host "[INFO] Загрузка списка публичных SOCKS5-прокси..." -ForegroundColor Cyan
    $Sources = @(
        @{ Url = "https://api.proxyscrape.com/v2/?request=displayproxies&protocol=socks5&timeout=4000&country=all"; Limit = 200 },
        @{ Url = "https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/socks5.txt"; Limit = 200 },
        @{ Url = "https://raw.githubusercontent.com/TheSpeedX/PROXY-List/master/socks5.txt"; Limit = 150 },
        @{ Url = "https://raw.githubusercontent.com/hookzof/socks5_list/master/proxy.txt"; Limit = 150 }
    )

    $Seen = New-Object System.Collections.Generic.HashSet[string]
    $Candidates = New-Object System.Collections.Generic.List[string]
    foreach ($src in $Sources) {
        $raw = & curl.exe -sL --max-time 6 $src.Url
        if ($raw) {
            $added = 0
            foreach ($line in ($raw -split "\r?\n")) {
                $t = $line.Trim()
                if ($t -match '^\d+\.\d+\.\d+\.\d+:\d+$' -and $Seen.Add($t)) {
                    $Candidates.Add($t)
                    $added++
                }
                if ($added -ge $src.Limit) { break }
            }
        }
    }

    if ($Candidates.Count -eq 0) {
        throw "Не удалось загрузить список прокси."
    }

    Write-Host "[INFO] Параллельная проверка прокси для Spotify ($($Candidates.Count) шт.)..." -ForegroundColor Cyan
    $Fallback = ""
    $BatchSize = 80
    $Pool = [runspacefactory]::CreateRunspacePool(1, 40)
    $Pool.Open()

    try {
        for ($offset = 0; $offset -lt $Candidates.Count; $offset += $BatchSize) {
            $end = [Math]::Min($offset + $BatchSize - 1, $Candidates.Count - 1)
            $batch = $Candidates[$offset..$end]
            $jobs = foreach ($px in $batch) {
                $ps = [powershell]::Create().AddScript({
                    param($px)
                    $r1 = & curl.exe -s -o NUL -w "%{http_code}" --socks5-hostname $px --max-time 4 "https://apresolve.spotify.com/?type=accesspoint"
                    if ($r1 -eq "200") {
                        $r3 = & curl.exe -s -o NUL -w "%{http_code}" --socks5-hostname $px --max-time 5 "https://login5.spotify.com"
                        $r2 = & curl.exe -sI -o NUL -w "%{http_code}" --socks5-hostname $px --max-time 5 "https://open.spotify.com"
                        $openOk = ($r2 -eq "200" -or $r2 -eq "301" -or $r2 -eq "302")
                        $loginOk = ($r3 -eq "200" -or $r3 -eq "404")
                        if ($openOk -and $loginOk) {
                            return [PSCustomObject]@{ Proxy = $px; Score = 2 }
                        }
                        if ($openOk -or $loginOk) {
                            return [PSCustomObject]@{ Proxy = $px; Score = 1 }
                        }
                    }
                    return $null
                }).AddArgument($px)
                $ps.RunspacePool = $Pool
                [PSCustomObject]@{ PS = $ps; Handle = $ps.BeginInvoke() }
            }

            foreach ($j in $jobs) {
                $res = $j.PS.EndInvoke($j.Handle)
                $j.PS.Dispose()
                if ($res) {
                    $item = $res | Select-Object -First 1
                    if ($item.Score -eq 2 -and -not $Chosen) {
                        $Chosen = $item.Proxy
                    } elseif ($item.Score -eq 1 -and -not $Fallback) {
                        $Fallback = $item.Proxy
                    }
                }
            }

            if ($Chosen) { break }
        }
    } finally {
        $Pool.Close()
        $Pool.Dispose()
    }

    if (-not $Chosen) { $Chosen = $Fallback }
    if (-not $Chosen) {
        throw "Не удалось найти прокси, пропускающий сервисы Spotify (apresolve/open/login5)."
    }
}

New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
$ExistingPrefs = @(Get-Content $PrefsPath)
# Backup original proxy lines once before our first modification
if (-not (Test-Path $BackupFile)) {
    $origProxyLines = @($ExistingPrefs | Where-Object { $_ -match '^network\.proxy\.(addr|mode)=' })
    [System.IO.File]::WriteAllLines($BackupFile, $origProxyLines, $Utf8NoBom)
}

$lines = @($ExistingPrefs | Where-Object { $_ -notmatch '^network\.proxy\.(addr|mode)=' })
$lines += "network.proxy.mode=4"
$lines += ("network.proxy.addr=" + $Q + $Chosen + "@socks5" + $Q)
[System.IO.File]::WriteAllLines($PrefsPath, $lines, $Utf8NoBom)

Set-Content -Path $Marker -Value $Chosen -Encoding ASCII

Write-Host "[OK] Прописан прокси для Spotify: $Chosen" -ForegroundColor Green
Write-Output "PROXY=$Chosen"
