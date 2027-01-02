# ==============================================================================
# NR-BREAK - Transactional Verified Windows Updater (v1.4.0+)
# ==============================================================================
param(
    [switch]$Force,
    [switch]$SkipService,
    [string]$RootDir = "",
    [string]$LocalZip = "",
    [string]$LocalSums = "",
    [string]$TargetVersion = ""
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$Root = if ($RootDir) { [System.IO.Path]::GetFullPath($RootDir) } else { Split-Path -Parent $PSScriptRoot }
$LogsDir = Join-Path $Root "logs"
New-Item -ItemType Directory -Force -Path $LogsDir | Out-Null
$UpdateLog = Join-Path $LogsDir "update.log"
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-UpdateLog {
    param([string]$Message)
    $Line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Write-Host $Message
    try {
        [System.IO.File]::AppendAllLines($UpdateLog, @($Line), $Utf8NoBom)
    } catch {}
}

function Normalize-SemVer {
    param([string]$Raw)
    if (-not $Raw) { return "0.0.0" }
    $clean = ($Raw.Trim() -replace '^[vV]', '')
    if ($clean -match '^(\d+)\.(\d+)\.(\d+)') {
        return "$($Matches[1]).$($Matches[2]).$($Matches[3])"
    }
    return $clean
}

function Compare-SemVer {
    param([string]$Left, [string]$Right)
    $lNorm = Normalize-SemVer $Left
    $rNorm = Normalize-SemVer $Right
    $lParts = @($lNorm.Split('.') | ForEach-Object { $n = 0; [void][int]::TryParse($_, [ref]$n); $n })
    $rParts = @($rNorm.Split('.') | ForEach-Object { $n = 0; [void][int]::TryParse($_, [ref]$n); $n })
    while ($lParts.Count -lt 3) { $lParts += 0 }
    while ($rParts.Count -lt 3) { $rParts += 0 }
    for ($i = 0; $i -lt 3; $i++) {
        if ($lParts[$i] -lt $rParts[$i]) { return -1 }
        if ($lParts[$i] -gt $rParts[$i]) { return 1 }
    }
    return 0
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

function Get-ExpectedHashFromSums {
    param([string]$SumsPath, [string]$FileName)
    if (-not (Test-Path $SumsPath)) { return $null }
    foreach ($line in (Get-Content $SumsPath -Encoding UTF8)) {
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

$VersionFile = Join-Path $Root "VERSION"
$LocalRaw = if (Test-Path $VersionFile) { (Get-Content $VersionFile -Raw).Trim() } else { "0.0.0" }
$LocalNorm = Normalize-SemVer $LocalRaw
Write-UpdateLog "[INFO] Local version: $LocalNorm (raw: $LocalRaw)"

$CacheDir = Join-Path $Root "_cache"
New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
$Stamp = (Get-Date -Format "yyyyMMdd-HHmmss") + "-" + [guid]::NewGuid().ToString("N").Substring(0,8)
$StageDir = Join-Path $CacheDir "update_stage_$Stamp"
$RollbackDir = Join-Path $CacheDir "update_rollback_$Stamp"

$ZipPath = ""
$SumsPath = ""
$ZipName = ""
$RemoteNorm = ""

# ------------------------------------------------------------------------------
# Phase 1: Discover, download, verify SHA-256 and stage BEFORE stopping service
# ------------------------------------------------------------------------------
if ($LocalZip) {
    if (-not (Test-Path $LocalZip)) { throw "Local archive not found: $LocalZip" }
    $ZipPath = [System.IO.Path]::GetFullPath($LocalZip)
    $ZipName = Split-Path -Leaf $ZipPath
    if (-not $LocalSums -or -not (Test-Path $LocalSums)) {
        throw "SHA256SUMS file is required for verified update (-LocalSums)."
    }
    $SumsPath = [System.IO.Path]::GetFullPath($LocalSums)
    $RemoteNorm = if ($TargetVersion) { Normalize-SemVer $TargetVersion } else { "999.0.0" }
} else {
    $Repo = "NasaRekkim/NR-BREAK"
    $ApiUrl = "https://api.github.com/repos/$Repo/releases/latest"
    $Token = $env:GITHUB_TOKEN
    if (-not $Token -and (Get-Command gh -ErrorAction SilentlyContinue)) {
        try { $Token = (& gh auth token 2>$null).Trim() } catch {}
    }
    $Headers = @{ "User-Agent" = "nr-break-updater/$LocalNorm" }
    if ($Token) { $Headers["Authorization"] = "Bearer $Token" }

    $Release = Invoke-RestMethod -Uri $ApiUrl -Headers $Headers -TimeoutSec 15
    $LatestTag = $Release.tag_name
    if ($LatestTag -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw "Invalid release tag." }
    $RemoteNorm = Normalize-SemVer $LatestTag
    Write-UpdateLog "[INFO] Latest GitHub release: $LatestTag (normalized: $RemoteNorm)"

    $cmp = Compare-SemVer -Left $LocalNorm -Right $RemoteNorm
    if ($cmp -ge 0 -and -not $Force) {
        if ($cmp -eq 0) {
            Write-UpdateLog "[OK] Already on latest release ($RemoteNorm). Use -Force to reinstall."
        } else {
            Write-UpdateLog "[OK] Local version ($LocalNorm) is newer than release ($RemoteNorm). Refusing downgrade without -Force."
        }
        exit 0
    }

    $ExpectedZipName = "NR-BREAK-$LatestTag-portable.zip"
    $Asset = $Release.assets | Where-Object { $_.name -eq $ExpectedZipName } | Select-Object -First 1
    if (-not $Asset) { throw "Expected portable archive not found in release $LatestTag." }

    $SumsAsset = $Release.assets | Where-Object { $_.name -eq "SHA256SUMS.txt" } | Select-Object -First 1
    if (-not $SumsAsset) { throw "Release $LatestTag is missing SHA256SUMS.txt; aborting unverified update." }

    $ZipName = $Asset.name
    $ZipPath = Join-Path $CacheDir $ZipName
    $SumsPath = Join-Path $CacheDir "SHA256SUMS-$RemoteNorm.txt"

    $ReleaseBase = "https://github.com/NasaRekkim/NR-BREAK/releases/download/$LatestTag"
    Write-UpdateLog "[INFO] Downloading SHA256SUMS.txt..."
    Invoke-WebRequest -Uri "$ReleaseBase/SHA256SUMS.txt" -OutFile $SumsPath -TimeoutSec 30
    Write-UpdateLog "[INFO] Downloading $ZipName..."
    Invoke-WebRequest -Uri "$ReleaseBase/$ExpectedZipName" -OutFile $ZipPath -TimeoutSec 120
}

# Verify SHA-256 of downloaded archive BEFORE touching the running service
$ExpectedHash = Get-ExpectedHashFromSums -SumsPath $SumsPath -FileName $ZipName
if (-not $ExpectedHash) {
    throw "No SHA-256 entry for '$ZipName' found in $SumsPath. Aborting before stopping service."
}
$ActualHash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($ActualHash -ne $ExpectedHash) {
    throw "SHA-256 mismatch for '$ZipName'! Expected: $ExpectedHash, Actual: $ActualHash. Aborting before stopping service."
}
Write-UpdateLog "[OK] Verified SHA-256 for $ZipName ($ActualHash)"
if (-not $LocalZip) {
    Assert-ReleaseProvenance -Artifact $ZipPath -Tag $LatestTag
} else {
    Write-UpdateLog "[WARN] Explicit local archive: verify its provenance independently before supplying -LocalZip."
}

# Extract and validate staging area BEFORE stopping service
New-Item -ItemType Directory -Force -Path $StageDir | Out-Null
try {
    Expand-Archive -Path $ZipPath -DestinationPath $StageDir -Force
    $Required = @("VERSION", "config\profile.args", "bin\win\winws2.exe")
    foreach ($req in $Required) {
        if (-not (Test-Path (Join-Path $StageDir $req))) {
            throw "Staging archive is missing required file: $req"
        }
    }
    $StagedVer = Normalize-SemVer (Get-Content (Join-Path $StageDir "VERSION") -Raw)
    if ((-not $LocalZip -or $TargetVersion) -and $StagedVer -ne $RemoteNorm) { throw "Staged VERSION does not match the expected release version." }
    if (-not $Force -and (Compare-SemVer -Left $LocalNorm -Right $StagedVer) -ge 0) {
        Write-UpdateLog "[OK] Staged version ($StagedVer) is not newer than local ($LocalNorm). Skipping."
        Remove-Item -Recurse -Force $StageDir -ErrorAction SilentlyContinue
        exit 0
    }
} catch {
    Remove-Item -Recurse -Force $StageDir -ErrorAction SilentlyContinue
    throw
}

# ------------------------------------------------------------------------------
# Phase 2: Preserve user files, stop service, backup current tree, apply + rollback
# ------------------------------------------------------------------------------
$PreserveRelPaths = @(
    "lists\domains-auto.txt",
    "lists\user-bypass.txt",
    "lists\user-exclude.txt",
    "logs-export.path"
)

$ServiceName = "win-dpi-bypass"
$WasRunning = $false
if (-not $SkipService) {
    $Svc = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    $WasRunning = ($null -ne $Svc -and $Svc.Status -eq "Running")
    if ($WasRunning) {
        Write-UpdateLog "[INFO] Stopping service $ServiceName..."
        Stop-Service -Name $ServiceName -Force
        Start-Sleep -Seconds 1
    }
}

New-Item -ItemType Directory -Force -Path $RollbackDir | Out-Null
$BackedUpFiles = New-Object System.Collections.Generic.List[string]
$CreatedFiles = New-Object System.Collections.Generic.List[string]

function Invoke-Rollback {
    Write-UpdateLog "[WARN] Rolling back modified files to previous consistent state..."
    $Failures = New-Object System.Collections.Generic.List[string]
    foreach ($rel in $CreatedFiles) {
        try {
            $dst = Join-Path $Root $rel
            if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Force -ErrorAction Stop }
        } catch { $Failures.Add("$rel : $($_.Exception.Message)") }
    }
    foreach ($rel in $BackedUpFiles) {
        try {
            $bak = Join-Path $RollbackDir $rel
            $dst = Join-Path $Root $rel
            if (-not (Test-Path -LiteralPath $bak -PathType Leaf)) { throw "Missing backup: $bak" }
            $d = Split-Path -Parent $dst
            if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
            Copy-Item -LiteralPath $bak -Destination $dst -Force -ErrorAction Stop
            if ((Get-FileHash -LiteralPath $bak -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash) { throw "Restored hash mismatch" }
        } catch { $Failures.Add("$rel : $($_.Exception.Message)") }
    }
    if ($Failures.Count) {
        throw "Rollback incomplete; backups retained at '$RollbackDir'. $($Failures -join '; ')"
    }
    Write-UpdateLog "[OK] Rollback complete."
}

function Restore-RunningService {
    if ($SkipService -or -not $WasRunning) { return }
    $script = Join-Path $Root "scripts\install-service.ps1"
    if (-not (Test-Path -LiteralPath $script -PathType Leaf)) { throw "Service installation script is missing" }
    & $script
    if ($LASTEXITCODE -ne 0) { throw "Service installation script failed with exit code $LASTEXITCODE" }
    if ((Get-Service -Name $ServiceName -ErrorAction Stop).Status -ne "Running") { throw "Service did not reach Running" }
}

$KeepBackup = $false
try {
    $StagedFiles = Get-ChildItem -Path $StageDir -Recurse -File | Sort-Object FullName
    foreach ($file in $StagedFiles) {
        $rel = $file.FullName.Substring($StageDir.Length).TrimStart('\', '/')
        $relNorm = $rel.Replace('/', '\')
        # Never overwrite preserved user files if they already exist locally
        $isPreserved = $false
        foreach ($pr in $PreserveRelPaths) {
            if ($relNorm -ieq $pr) { $isPreserved = $true; break }
        }
        $dst = Join-Path $Root $rel
        if ($isPreserved -and (Test-Path $dst)) {
            continue
        }

        if (Test-Path -LiteralPath $dst -PathType Container) { throw "Target path is a directory, expected a file: $rel" }
        if (Test-Path $dst) {
            try {
                if ((Get-FileHash $file.FullName -Algorithm SHA256).Hash -eq (Get-FileHash $dst -Algorithm SHA256).Hash) {
                    continue
                }
            } catch {}
            $bakPath = Join-Path $RollbackDir $rel
            $bakDir = Split-Path -Parent $bakPath
            if (-not (Test-Path $bakDir)) { New-Item -ItemType Directory -Force -Path $bakDir | Out-Null }
            Copy-Item -LiteralPath $dst -Destination $bakPath -Force -ErrorAction Stop
            $BackedUpFiles.Add($rel)
        } else {
            $CreatedFiles.Add($rel)
        }

        $dstDir = Split-Path -Parent $dst
        if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Force -Path $dstDir | Out-Null }
        Copy-Item -LiteralPath $file.FullName -Destination $dst -Force -ErrorAction Stop
        if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash) { throw "Updated file hash mismatch: $rel" }
    }

    # Validate new configuration with --dry-run before finalizing
    $InstallScript = Join-Path $Root "scripts\install-service.ps1"
    if ((-not $SkipService) -and (Test-Path $InstallScript)) {
        Write-UpdateLog "[INFO] Validating updated profile (--dry-run)..."
        & $InstallScript -ConfOnly
        if ($LASTEXITCODE -ne 0) {
            throw "Updated configuration failed winws2 --dry-run validation."
        }
    }

    Restore-RunningService
    Write-UpdateLog "[OK] Successfully updated NR-BREAK from $LocalNorm to $StagedVer"
} catch {
    $OriginalError = $_
    Write-UpdateLog "[ERROR] Update failed: $($OriginalError.Exception.Message)"
    try {
        if (-not $SkipService -and $WasRunning) {
            $current = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
            if ($current -and $current.Status -ne "Stopped") { Stop-Service -Name $ServiceName -Force -ErrorAction Stop }
        }
        Invoke-Rollback
        Restore-RunningService
    } catch {
        $KeepBackup = $true
        Write-UpdateLog "[ERROR] Recovery failed; backup retained at '$RollbackDir': $($_.Exception.Message)"
        throw "Update failed: $($OriginalError.Exception.Message); recovery failed: $($_.Exception.Message); backup retained at '$RollbackDir'."
    }
    throw $OriginalError
} finally {
    Remove-Item -Recurse -Force $StageDir -ErrorAction SilentlyContinue
    if (-not $KeepBackup) { Remove-Item -Recurse -Force $RollbackDir -ErrorAction SilentlyContinue }
}
