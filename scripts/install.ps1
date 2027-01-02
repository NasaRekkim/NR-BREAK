# ==============================================================================
# NR-BREAK - Verified 1-Command Windows Installer (Windows 10/11 x64)
# Downloads the latest GitHub release installer + SHA256SUMS.txt, verifies
# SHA-256 before execution, optionally configures Windows DoH, installs into
# C:\Program Files\NR-BREAK, and starts the win-dpi-bypass service.
# ==============================================================================
param(
    [switch]$SkipDoH,
    [switch]$ConfigureDoH,
    [switch]$AddDefenderExclusion,
    [switch]$NoStartService,
    [switch]$NoLaunch,
    [switch]$Silent,
    [string]$Version = "",
    [switch]$Elevated
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdmin)) {
    if ($PSCommandPath -and (Test-Path $PSCommandPath)) {
        Write-Host "[INFO] Запрос прав администратора (UAC)..." -ForegroundColor Cyan
        $passArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"", "-Elevated")
        if ($SkipDoH) { $passArgs += "-SkipDoH" }
        if ($ConfigureDoH) { $passArgs += "-ConfigureDoH" }
        if ($AddDefenderExclusion) { $passArgs += "-AddDefenderExclusion" }
        if ($NoStartService) { $passArgs += "-NoStartService" }
        if ($NoLaunch) { $passArgs += "-NoLaunch" }
        if ($Silent) { $passArgs += "-Silent" }
        if ($Version) { $passArgs += @("-Version", "`"$Version`"") }
        Start-Process -FilePath "powershell.exe" -ArgumentList ($passArgs -join " ") -Verb RunAs
        exit 0
    } else {
        throw "Запустите PowerShell от имени администратора."
    }
}

function Assert-ReleaseProvenance {
    param([string]$Artifact, [string]$Tag)
    if ($Tag -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') {
        throw "Unexpected release tag; refusing to execute an unverified artifact."
    }
    $Cli = Get-Command gh.exe -CommandType Application -ErrorAction SilentlyContinue
    if (-not $Cli) {
        throw "Install the official GitHub CLI (gh) and authenticate before installing or updating NR-BREAK. Artifact provenance is required."
    }
    & $Cli.Source attestation verify $Artifact --repo "NasaRekkim/NR-BREAK" --signer-workflow "NasaRekkim/NR-BREAK/.github/workflows/release.yml" --source-ref "refs/tags/$Tag" --deny-self-hosted-runners
    if ($LASTEXITCODE -ne 0) {
        throw "Release provenance verification failed; no artifact will be executed."
    }
}

function Get-ExpectedSha256 {
    param([string]$SumsPath, [string]$FileName)
    foreach ($line in (Get-Content -Path $SumsPath -Encoding UTF8)) {
        if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$') {
            $hash = $Matches[1].ToLowerInvariant()
            $name = Split-Path -Leaf $Matches[2].Trim()
            if ($name -ieq $FileName) {
                return $hash
            }
        }
    }
    return $null
}

function Enable-WindowsDoH {
    Write-Host "[1/4] Настройка DNS / DoH в Windows (8.8.8.8, 1.1.1.1)..." -ForegroundColor Cyan
    try {
        $route = Get-NetRoute -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue |
            Sort-Object RouteMetric, InterfaceMetric |
            Select-Object -First 1
        if (-not $route) {
            Write-Host "[WARN] Активный сетевой интерфейс не найден — шаг DoH пропущен." -ForegroundColor Yellow
            return
        }
        $ifaceIndex = $route.InterfaceIndex
        $adapter = Get-NetAdapter -InterfaceIndex $ifaceIndex -ErrorAction SilentlyContinue
        $ifaceName = if ($adapter) { $adapter.Name } else { "Index $ifaceIndex" }

        Set-DnsClientServerAddress -InterfaceIndex $ifaceIndex -ServerAddresses @("8.8.8.8", "1.1.1.1") -ErrorAction Stop

        if (Get-Command Add-DnsClientDohServerAddress -ErrorAction SilentlyContinue) {
            $dohList = @(
                @{ Ip = "8.8.8.8"; Template = "https://dns.google/dns-query" },
                @{ Ip = "1.1.1.1"; Template = "https://cloudflare-dns.com/dns-query" }
            )
            foreach ($d in $dohList) {
                $existing = Get-DnsClientDohServerAddress -ServerAddress $d.Ip -ErrorAction SilentlyContinue
                if ($existing) {
                    if (-not (Get-Command Set-DnsClientDohServerAddress -ErrorAction SilentlyContinue)) {
                        throw "Cannot update existing DoH entry for $($d.Ip): Set-DnsClientDohServerAddress unavailable."
                    }
                    Set-DnsClientDohServerAddress -ServerAddress $d.Ip -DohTemplate $d.Template -AllowFallbackToUdp $true -AutoUpgrade $true -ErrorAction Stop | Out-Null
                } else {
                    Add-DnsClientDohServerAddress -ServerAddress $d.Ip -DohTemplate $d.Template -AllowFallbackToUdp $true -AutoUpgrade $true -ErrorAction Stop | Out-Null
                }
            }
            Write-Host "[OK] DNS + DoH (auto-upgrade с fallback) включены на интерфейсе '$ifaceName'." -ForegroundColor Green
        } else {
            Write-Host "[OK] DNS 8.8.8.8 / 1.1.1.1 выставлен на '$ifaceName' (на Windows 10 дополнительно включите DoH в браузере)." -ForegroundColor Green
        }
    } catch {
        Write-Host "[WARN] Не удалось автоматически настроить DNS/DoH: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

$WorkDir = $null
$ExitCode = 0

try {
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  NR-BREAK - Автоматическая установка (Windows x64)" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan

    # Network settings are unchanged unless explicitly requested, and only after installation.
    $doDoh = $ConfigureDoH.IsPresent -and -not $SkipDoH.IsPresent
    if (-not $Silent -and -not $SkipDoH -and -not $ConfigureDoH) {
        $ans = Read-Host "Настроить DNS/DoH после установки? [y/N]"
        $doDoh = $ans -match '^[yYдД]'
    }

    # Step 2: Query GitHub Releases and download verified NSIS installer
    Write-Host "[2/4] Загрузка последнего релиза NR-BREAK и SHA256SUMS.txt..." -ForegroundColor Cyan
    $Repo = "NasaRekkim/NR-BREAK"
    $ApiUrl = if ($Version) {
        $tag = if ($Version.StartsWith("v")) { $Version } else { "v$Version" }
        "https://api.github.com/repos/$Repo/releases/tags/$tag"
    } else {
        "https://api.github.com/repos/$Repo/releases/latest"
    }

    $Headers = @{ "User-Agent" = "nr-break-bootstrap-installer" }
    $Release = Invoke-RestMethod -Uri $ApiUrl -Headers $Headers -TimeoutSec 20
    $Tag = $Release.tag_name
    if ($Tag -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw "Invalid release tag." }

    $ExpectedSetupName = "NR-BREAK_$($Tag.Substring(1))_x64-setup.exe"
    $SetupAsset = $Release.assets | Where-Object { $_.name -eq $ExpectedSetupName } | Select-Object -First 1
    $SumsAsset = $Release.assets | Where-Object { $_.name -eq "SHA256SUMS.txt" } | Select-Object -First 1

    if (-not $SetupAsset) { throw "В релизе $Tag не найден установщик NR-BREAK_*_x64-setup.exe." }
    if (-not $SumsAsset) { throw "В релизе $Tag отсутствует SHA256SUMS.txt; установка без проверки целостности отменена." }

    $WorkDir = Join-Path $env:TEMP ("nr-break-install-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null

    $SetupPath = Join-Path $WorkDir $SetupAsset.name
    $SumsPath = Join-Path $WorkDir "SHA256SUMS.txt"

    $ReleaseBase = "https://github.com/NasaRekkim/NR-BREAK/releases/download/$Tag"
    Invoke-WebRequest -Uri "$ReleaseBase/SHA256SUMS.txt" -Headers $Headers -OutFile $SumsPath -TimeoutSec 30 -UseBasicParsing
    Invoke-WebRequest -Uri "$ReleaseBase/$ExpectedSetupName" -Headers $Headers -OutFile $SetupPath -TimeoutSec 120 -UseBasicParsing

    $Expected = Get-ExpectedSha256 -SumsPath $SumsPath -FileName $SetupAsset.name
    if (-not $Expected) {
        throw "В SHA256SUMS.txt не найдена запись для $($SetupAsset.name)."
    }
    $Actual = (Get-FileHash -Path $SetupPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($Actual -ne $Expected) {
        throw "Несовпадение SHA-256 для $($SetupAsset.name)! Ожидалось: $Expected, получено: $Actual."
    }
    Write-Host "[OK] Релиз $Tag проверен по SHA-256 ($Actual)." -ForegroundColor Green
    Assert-ReleaseProvenance -Artifact $SetupPath -Tag $Tag

    $InstallDir = "C:\Program Files\NR-BREAK"
    if ($AddDefenderExclusion) {
        Write-Warning "Флаг -AddDefenderExclusion устарел и игнорируется. Настройки Windows Defender не изменяются."
    }

    # Step 3: Silent perMachine NSIS installation (preserves user-*.txt via hooks.nsh)
    Write-Host "[3/4] Установка NR-BREAK $Tag в $InstallDir..." -ForegroundColor Cyan
    $proc = Start-Process -FilePath $SetupPath -ArgumentList "/S" -Wait -PassThru
    if ($proc.ExitCode -ne 0) {
        throw "Установщик завершился с кодом $($proc.ExitCode)."
    }

    $InstallSvc = Join-Path $InstallDir "scripts\install-service.ps1"
    if (-not (Test-Path $InstallSvc)) {
        throw "После установки не найден $InstallSvc."
    }

    # Step 4: Register and start win-dpi-bypass service
    if (-not $NoStartService) {
        Write-Host "[4/4] Установка и запуск службы win-dpi-bypass..." -ForegroundColor Cyan
        & $InstallSvc
        $svc = Get-Service -Name "win-dpi-bypass" -ErrorAction SilentlyContinue
        if ($svc -and $svc.Status -eq "Running") {
            Write-Host "[OK] Служба win-dpi-bypass запущена (Running)." -ForegroundColor Green
        } else {
            Write-Host "[WARN] Служба не перешла в Running; откройте NR-BREAK и проверьте конфликты или logs\." -ForegroundColor Yellow
        }
    } else {
        Write-Host "[4/4] Запуск службы пропущен (-NoStartService)." -ForegroundColor Gray
    }

    if ($doDoh -and ($NoStartService -or ($svc -and $svc.Status -eq "Running"))) {
        Enable-WindowsDoH
    }

    $ExePath = Join-Path $InstallDir "nr-break.exe"
    if (-not $NoLaunch -and (Test-Path $ExePath)) {
        Start-Process -FilePath $ExePath -WorkingDirectory $InstallDir
    }

    Write-Host ""
    Write-Host "[OK] NR-BREAK $Tag готов к работе!" -ForegroundColor Green
} catch {
    $ExitCode = 1
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
} finally {
    if ($WorkDir -and (Test-Path $WorkDir)) {
        Remove-Item -Recurse -Force $WorkDir -ErrorAction SilentlyContinue
    }
    if ($Elevated -and -not $Silent) {
        Write-Host ""
        Read-Host "Нажмите Enter для закрытия окна" | Out-Null
    }
}

exit $ExitCode
