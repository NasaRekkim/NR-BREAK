# ==============================================================================
# NR-BREAK - Experimental Opt-In SOCKS5 Proxy Helper for Spotify (v1.4.0+)
# Requires an explicitly supplied trusted proxy (-CustomProxy).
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
        Write-Host "[OK] Восстановлены исходные настройки прокси Spotify из бэкапа." -ForegroundColor Green
    } else {
        $lines += "network.proxy.mode=1"
        Write-Host "[OK] Прокси для Spotify отключён (network.proxy.mode=1)." -ForegroundColor Green
    }
    [System.IO.File]::WriteAllLines($PrefsPath, $lines, $Utf8NoBom)
    Remove-Item -Force $BackupFile -ErrorAction SilentlyContinue
    Remove-Item -Force $Marker -ErrorAction SilentlyContinue
    Remove-Item -Force $OldMarker -ErrorAction SilentlyContinue
    exit 0
}

$Chosen = $CustomProxy.Trim()
if ([string]::IsNullOrWhiteSpace($Chosen) -or $Chosen -notmatch '^[a-zA-Z0-9.\-]+:([0-9]{1,5})$') {
    throw "Укажите доверенный SOCKS5-прокси в формате host:port. Автоматический поиск публичных прокси отключён."
}
$Port = [int]$Matches[1]
if ($Port -lt 1 -or $Port -gt 65535) {
    throw "Порт прокси должен быть от 1 до 65535."
}
Write-Host "[INFO] Используется пользовательский SOCKS5: $Chosen" -ForegroundColor Cyan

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
