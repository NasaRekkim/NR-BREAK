# ==============================================================================
# NR-BREAK - Autonomous Tor + Snowflake Gateway (127.0.0.1:9050)
# ==============================================================================
param(
    [switch]$Stop,
    [switch]$Status,
    [switch]$PrepareOnly,
    [string]$LocalBundle
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor 12288
} catch {}

$Root = Split-Path -Parent $PSScriptRoot
$TorDir = Join-Path $Root "_cache\tor"
. (Join-Path $PSScriptRoot "gateway-cache.ps1")
. (Join-Path $PSScriptRoot "process-identity.ps1")
$TorExe = Join-Path $TorDir "tor\tor.exe"
$PtDir = Join-Path $TorDir "tor\pluggable_transports"
$LyrebirdExe = Join-Path $PtDir "lyrebird.exe"
$SnowflakeLegacyExe = Join-Path $PtDir "snowflake-client.exe"
$TorData = Join-Path $TorDir "data"
$TorRc = Join-Path $TorDir "torrc"
$TorLog = Join-Path $TorDir "tor.log"
$ExpectedSha256 = "A604C095282582FB7A466A47C945715F0EA148CBE8BBFE71A070970C702DBBD9"

if ($PSBoundParameters.ContainsKey('LocalBundle') -and (-not $PrepareOnly -or $Stop -or $Status -or [string]::IsNullOrWhiteSpace($LocalBundle))) {
    throw 'Use -PrepareOnly -LocalBundle <official archive path> without -Stop or -Status.'
}

$Existing = Get-NrOwnProcesses -OwnerRoot $TorDir -Names @("tor")

if ($Status) {
    if ($Existing) {
        Write-Host "[OK] Шлюз Tor + Snowflake работает (127.0.0.1:9050, PID: $($Existing.Id))" -ForegroundColor Green
    } else {
        Write-Host "[INFO] Шлюз Tor остановлен." -ForegroundColor Yellow
    }
    exit 0
}

if ($Stop) {
    Stop-NrOwnProcesses -OwnerRoot $TorDir -Names @("tor","lyrebird","snowflake-client")
    Write-Host "[OK] Шлюз Tor остановлен." -ForegroundColor Green
    exit 0
}

if ($Existing) {
    if ($PSBoundParameters.ContainsKey('LocalBundle')) {
        throw 'Stop the NR-BREAK gateway before importing a Tor bundle.'
    }
    Write-Host "[OK] Шлюз уже запущен на 127.0.0.1:9050 (PID: $($Existing.Id))." -ForegroundColor Green
    exit 0
}

New-Item -ItemType Directory -Force -Path $TorDir | Out-Null
$Archive = Join-Path $TorDir "tor-expert-bundle-windows-x86_64-16.0.4.tar.gz"
$lock = [IO.File]::Open((Join-Path $TorDir '.prepare.lock'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
try {
    if ($PSBoundParameters.ContainsKey('LocalBundle')) {
        Import-NrVerifiedTorBundle -Source $LocalBundle -Archive $Archive -ExpectedSha256 $ExpectedSha256
    }
    if ((Test-Path -LiteralPath $Archive) -and (Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -ne $ExpectedSha256) {
        Remove-Item -LiteralPath $Archive -Force
        throw "Cached Tor bundle failed SHA-256 verification; retry to download it again."
    }
    if (-not (Test-Path -LiteralPath $Archive)) {
        Write-Host "[INFO] Downloading verified Tor Expert Bundle 16.0.4 (~23 MB)..."
        $Urls = @(
            "https://dist.torproject.org/torbrowser/16.0.4/tor-expert-bundle-windows-x86_64-16.0.4.tar.gz",
            "https://archive.torproject.org/tor-package-archive/torbrowser/16.0.4/tor-expert-bundle-windows-x86_64-16.0.4.tar.gz"
        )
        $tempArchive = "$Archive.download"
        try {
            foreach ($Url in $Urls) {
                Remove-Item -LiteralPath $tempArchive -Force -ErrorAction SilentlyContinue
                & curl.exe --fail -L --retry 2 --retry-delay 1 --max-time 120 -o $tempArchive $Url
                if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tempArchive -PathType Leaf)) { continue }
                if ((Get-FileHash -LiteralPath $tempArchive -Algorithm SHA256).Hash -ne $ExpectedSha256) {
                    throw "Downloaded Tor bundle failed SHA-256 verification."
                }
                Move-Item -LiteralPath $tempArchive -Destination $Archive
                break
            }
        } finally {
            Remove-Item -LiteralPath $tempArchive -Force -ErrorAction SilentlyContinue
        }
        if (-not (Test-Path -LiteralPath $Archive)) { throw "Could not download Tor Expert Bundle using normal TLS validation. Obtain the official pinned archive on a trusted connection and run gateway.ps1 -PrepareOnly -LocalBundle <path>." }
    }
    Install-VerifiedTorCache -Archive $Archive -Destination $TorDir -ExpectedSha256 $ExpectedSha256
} finally {
    $lock.Dispose()
}
if ($PrepareOnly) { exit 0 }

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

if ((Test-Path $TorLog) -and ((Get-Content $TorLog -Raw -ErrorAction SilentlyContinue) -match "Bootstrapped 100%")) {
    Write-Host "[OK] Local gateway ready: 127.0.0.1:9050" -ForegroundColor Green
} else {
    Write-Host "[WARN] Local gateway is still bootstrapping (127.0.0.1:9050)." -ForegroundColor Yellow
}
