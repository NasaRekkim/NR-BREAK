# ==============================================================================
# NR-BREAK - Autonomous Tor + Snowflake Gateway (127.0.0.1:9050)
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
$LyrebirdExe = Join-Path $PtDir "lyrebird.exe"
$SnowflakeLegacyExe = Join-Path $PtDir "snowflake-client.exe"
$TorData = Join-Path $TorDir "data"
$TorRc = Join-Path $TorDir "torrc"
$TorLog = Join-Path $TorDir "tor.log"
$ExpectedSha256 = "A604C095282582FB7A466A47C945715F0EA148CBE8BBFE71A070970C702DBBD9"

$Existing = Get-Process -Name "tor" -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $TorExe }

if ($Status) {
    if ($Existing) {
        Write-Host "[OK] Шлюз Tor + Snowflake работает (127.0.0.1:9050, PID: $($Existing.Id))" -ForegroundColor Green
    } else {
        Write-Host "[INFO] Шлюз Tor остановлен." -ForegroundColor Yellow
    }
    exit 0
}

if ($Stop) {
    foreach ($pName in @("tor", "lyrebird", "snowflake-client")) {
        Get-Process -Name $pName -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$TorDir*" } | Stop-Process -Force -ErrorAction SilentlyContinue
    }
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
    Write-Host "[INFO] Первый запуск: скачивание Tor Expert Bundle 16.0.4 (~23 MB)..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $TorDir | Out-Null
    $Archive = Join-Path $TorDir "tor.tar.gz"
    $Urls = @(
        "https://github.com/NasaRekkim/NR-BREAK/releases/download/tor-bundle/tor-expert-bundle-windows-x86_64-16.0.4.tar.gz",
        "https://dist.torproject.org/torbrowser/16.0.4/tor-expert-bundle-windows-x86_64-16.0.4.tar.gz"
    )
    $Downloaded = $false
    foreach ($Url in $Urls) {
        Remove-Item -Force $Archive -ErrorAction SilentlyContinue
        & curl.exe -L --retry 3 --retry-delay 1 --retry-all-errors --speed-limit 10000 --speed-time 10 --max-time 120 -o $Archive $Url
        if ((Test-Path $Archive) -and (Get-Item $Archive).Length -gt 10000000) {
            $actualHash = (Get-FileHash -Path $Archive -Algorithm SHA256).Hash.ToUpperInvariant()
            if ($actualHash -ne $ExpectedSha256) {
                Remove-Item -Force $Archive -ErrorAction SilentlyContinue
                throw "Ошибка проверки SHA256 для Tor Expert Bundle (ожидался $ExpectedSha256, получен $actualHash)."
            }
            $Downloaded = $true
            break
        }
    }
    if (-not $Downloaded) {
        Remove-Item -Force $Archive -ErrorAction SilentlyContinue
        throw "Не удалось скачать или проверить Tor Expert Bundle. Проверьте интернет-соединение и повторите попытку."
    }
    Write-Host "[INFO] Распаковка Tor + Pluggable Transports..." -ForegroundColor Cyan
    & tar -xzf $Archive -C $TorDir
    Remove-Item -Force $Archive -ErrorAction SilentlyContinue
}

if (-not (Test-Path $TorExe)) {
    throw "Не найден $TorExe после распаковки."
}

New-Item -ItemType Directory -Force -Path $TorData | Out-Null
$SnowflakeRel = if (Test-Path $LyrebirdExe) { "tor\pluggable_transports\lyrebird.exe" } elseif (Test-Path $SnowflakeLegacyExe) { "tor\pluggable_transports\snowflake-client.exe" } else { throw "Не найден lyrebird.exe / snowflake-client.exe" }

$TorTemplate = Join-Path $Root "config\torrc.template"
if (Test-Path $TorTemplate) {
    $TemplateText = Get-Content -Path $TorTemplate -Raw -Encoding UTF8
    $Rendered = $TemplateText.Replace("{{SNOWFLAKE_EXE}}", $SnowflakeRel)
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($TorRc, $Rendered, $Utf8NoBom)
} else {
    $Lines = @(
        "SocksPort 9050",
        "DataDirectory data",
        "AvoidDiskWrites 1",
        "ConnectionPadding 0",
        "NumEntryGuards 3",
        "CircuitBuildTimeout 15",
        "LearnCircuitBuildTimeout 0",
        "WarnUnsafeSocks 0",
        "SafeLogging 1",
        "UseBridges 1",
        "Log notice file tor.log",
        "ClientTransportPlugin snowflake exec $SnowflakeRel",
        "Bridge snowflake 192.0.2.3:80 2B280B23E1107BB62ABFC40DDCC8824814F80A72 fingerprint=2B280B23E1107BB62ABFC40DDCC8824814F80A72 url=https://1098762253.rsc.cdn77.org/ fronts=www.cdn77.com ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.nextcloud.com:3478,stun:stun.nextcloud.com:443 utls-imitate=hellorandomizedalpn",
        "Bridge snowflake 192.0.2.4:80 8838024498816A039FCBBAB14E6F40A0843051FA fingerprint=8838024498816A039FCBBAB14E6F40A0843051FA url=https://1098762253.rsc.cdn77.org/ fronts=www.cdn77.com ice=stun:stun.epygi.com:3478,stun:stun.uls.co.za:3478,stun:stun.voipgate.com:3478,stun:stun.mixvoip.com:3478,stun:stun.nextcloud.com:3478,stun:stun.nextcloud.com:443 utls-imitate=hellorandomizedalpn"
    )
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines($TorRc, $Lines, $Utf8NoBom)
}
Remove-Item -Force $TorLog -ErrorAction SilentlyContinue

Write-Host "[INFO] Запуск фонового шлюза Tor + Snowflake (127.0.0.1:9050)..." -ForegroundColor Cyan
$null = Start-Process -FilePath $TorExe -ArgumentList "-f torrc" -WorkingDirectory $TorDir -WindowStyle Hidden

for ($i = 0; $i -lt 50; $i++) {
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
