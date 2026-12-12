# ==============================================================================
# NR-BREAK - Autonomous Tor (obfs4 + Snowflake) Gateway (127.0.0.1:9050)
# ==============================================================================
param(
    [switch]$Stop,
    [switch]$Status
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor 12288
} catch {}

$Root = Split-Path -Parent $PSScriptRoot
$TorDir = Join-Path $Root "_cache\tor"
$TorExe = Join-Path $TorDir "tor\tor.exe"
$PtDir = Join-Path $TorDir "tor\pluggable_transports"
$Obfs4Exe = Join-Path $PtDir "lyrebird.exe"
$SnowflakeExe = Join-Path $PtDir "snowflake-client.exe"
$PtConfigPath = Join-Path $PtDir "pt_config.json"
$TorData = Join-Path $TorDir "data"
$TorRc = Join-Path $TorDir "torrc"
$TorLog = Join-Path $TorDir "tor.log"

$Existing = Get-Process -Name "tor" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $TorExe }

if ($Status) {
    if ($Existing) {
        Write-Host "[OK] Шлюз Tor (obfs4 + Snowflake) работает (127.0.0.1:9050, PID: $($Existing.Id))" -ForegroundColor Green
    } else {
        Write-Host "[INFO] Шлюз Tor остановлен." -ForegroundColor Yellow
    }
    exit 0
}

if ($Stop) {
    Get-Process -Name "tor", "lyrebird", "snowflake-client" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Write-Host "[OK] Шлюз Tor остановлен." -ForegroundColor Green
    exit 0
}

if ($Existing) {
    Write-Host "[OK] Шлюз уже запущен на 127.0.0.1:9050 (PID: $($Existing.Id))." -ForegroundColor Green
    $ip = & curl.exe -s --socks5-hostname 127.0.0.1:9050 --max-time 8 https://api.ipify.org
    if ($ip) {
        Write-Host "[OK] Внешний IP шлюза: $ip" -ForegroundColor Cyan
    }
    exit 0
}

if (-not (Test-Path $TorExe)) {
    Write-Host "[INFO] Первый запуск: скачивание Tor Expert Bundle (~24 MB)..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $TorDir | Out-Null
    $Archive = Join-Path $TorDir "tor.tar.gz"
    $Url = "https://archive.torproject.org/tor-package-archive/torbrowser/14.0.8/tor-expert-bundle-windows-x86_64-14.0.8.tar.gz"
    & curl.exe -L --retry 2 --max-time 120 -o $Archive $Url
    if (-not (Test-Path $Archive) -or (Get-Item $Archive).Length -lt 1000000) {
        Remove-Item -Force $Archive -ErrorAction SilentlyContinue
        throw "Не удалось скачать Tor Expert Bundle. Включите DPI-обход и повторите попытку."
    }
    Write-Host "[INFO] Распаковка Tor + Pluggable Transports..." -ForegroundColor Cyan
    & tar -xzf $Archive -C $TorDir
    Remove-Item -Force $Archive -ErrorAction SilentlyContinue
}

if (-not (Test-Path $TorExe)) {
    throw "Не найден $TorExe после распаковки."
}

New-Item -ItemType Directory -Force -Path $TorData | Out-Null

$TorDataEsc = $TorData.Replace("\", "\\")
$Obfs4Esc = $Obfs4Exe.Replace("\", "\\")
$SnowflakeEsc = $SnowflakeExe.Replace("\", "\\")

$Lines = New-Object System.Collections.Generic.List[string]
$Lines.Add("SocksPort 9050")
$Lines.Add("DataDirectory $TorDataEsc")
$Lines.Add("AvoidDiskWrites 1")
$Lines.Add("ConnectionPadding 0")
$Lines.Add("NumEntryGuards 3")
$Lines.Add("CircuitBuildTimeout 15")
$Lines.Add("LearnCircuitBuildTimeout 0")
$Lines.Add("UseBridges 1")

if (Test-Path $Obfs4Exe) {
    $Lines.Add("ClientTransportPlugin obfs4 exec $Obfs4Esc")
}
if (Test-Path $SnowflakeExe) {
    $Lines.Add("ClientTransportPlugin snowflake exec $SnowflakeEsc")
}

$BridgesAdded = 0
if (Test-Path $PtConfigPath) {
    try {
        $ptCfg = Get-Content $PtConfigPath -Raw | ConvertFrom-Json
        if ((Test-Path $Obfs4Exe) -and $ptCfg.bridges.obfs4) {
            foreach ($b in $ptCfg.bridges.obfs4) {
                $Lines.Add("Bridge $b")
                $BridgesAdded++
            }
        }
        if ((Test-Path $SnowflakeExe) -and $ptCfg.bridges.snowflake) {
            foreach ($b in $ptCfg.bridges.snowflake) {
                $Lines.Add("Bridge $b")
                $BridgesAdded++
            }
        }
    } catch {}
}

if ($BridgesAdded -eq 0) {
    $Lines.Add("Bridge obfs4 193.11.166.194:27015 2D82C2E354D531A68469ADF7F878FA6060C6BACA cert=4TLQPJrTSaDffMK7Nbao6LC7G9OW/NHkUwIdjLSS3KYf0Nv4/nQiiI8dY2TcsQx01NniQg iat-mode=0")
    $Lines.Add("Bridge obfs4 193.11.166.194:27020 86AC7B8D430DAC4117E9F42C9EAED18133863AAF cert=0LDeJH4JzMDtkJJrFphJCiPqKx7loozKN7VNfuukMGfHO0Z8OGdzHVkhVAOfo1mUdv9cMg iat-mode=0")
    $Lines.Add("Bridge obfs4 85.31.186.98:443 011F2599C0E9B27EE74B353155E244813763C3E5 cert=ayq0XzCwhpdysn5o0EyDUbmSOx3X/oTEbzDMvczHOdBJKlvIdHHLJGkZARtT4dcBFArPPg iat-mode=0")
}

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllLines($TorRc, $Lines, $Utf8NoBom)

Write-Host "[INFO] Запуск фонового шлюза Tor (obfs4 + Snowflake, 127.0.0.1:9050)..." -ForegroundColor Cyan
$null = Start-Process -FilePath $TorExe -ArgumentList "-f `"$TorRc`"" -WindowStyle Hidden -RedirectStandardOutput $TorLog

for ($i = 0; $i -lt 45; $i++) {
    Start-Sleep -Seconds 1
    if (Test-Path $TorLog) {
        $content = Get-Content $TorLog -Raw -ErrorAction SilentlyContinue
        if ($content -match "Bootstrapped 100%") {
            break
        }
    }
}

$ip = & curl.exe -s --socks5-hostname 127.0.0.1:9050 --max-time 8 https://api.ipify.org
if ($ip) {
    Write-Host "[OK] Шлюз готов! Локальный SOCKS5: 127.0.0.1:9050 | Внешний IP: $ip" -ForegroundColor Green
} else {
    Write-Host "[WARN] Шлюз запущен в фоне, подключение ещё завершается (127.0.0.1:9050)." -ForegroundColor Yellow
}
