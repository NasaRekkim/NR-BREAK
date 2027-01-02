# ==============================================================================
# NR-BREAK - Automated Tests for Transactional Verified Updater (v1.4.0)
# ==============================================================================
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$Updater = Join-Path $RepoRoot "scripts\update.ps1"
if (-not (Test-Path $Updater)) { throw "Updater not found: $Updater" }

$TestRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("nr-break-updater-test-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $TestRoot | Out-Null

function Assert-Eq {
    param($Actual, $Expected, [string]$Label)
    if ($Actual -ne $Expected) {
        throw "ASSERT FAILED [$Label]: expected '$Expected', got '$Actual'"
    }
    Write-Host "[PASS] $Label" -ForegroundColor Green
}

function New-MockInstall {
    param([string]$Dir, [string]$Ver)
    New-Item -ItemType Directory -Force -Path (Join-Path $Dir "lists"), (Join-Path $Dir "config"), (Join-Path $Dir "bin\win"), (Join-Path $Dir "logs") | Out-Null
    Set-Content -Path (Join-Path $Dir "VERSION") -Value $Ver -NoNewline
    Set-Content -Path (Join-Path $Dir "config\profile.args") -Value "--original-profile" -NoNewline
    Set-Content -Path (Join-Path $Dir "bin\win\winws2.exe") -Value "mock-bin-$Ver" -NoNewline
    Set-Content -Path (Join-Path $Dir "lists\user-bypass.txt") -Value "my-custom-bypass.example"
    Set-Content -Path (Join-Path $Dir "lists\user-exclude.txt") -Value "my-private-exclude.example"
    Set-Content -Path (Join-Path $Dir "lists\domains-auto.txt") -Value "auto.example"
    Set-Content -Path (Join-Path $Dir "logs-export.path") -Value "sentinel-export-path"
}

function New-MockPackage {
    param([string]$PkgDir, [string]$ZipPath, [string]$SumsPath, [string]$Ver, [bool]$CorruptHash = $false, [bool]$MissingRequired = $false)
    if (Test-Path $PkgDir) { Remove-Item -Recurse -Force $PkgDir }
    New-Item -ItemType Directory -Force -Path (Join-Path $PkgDir "lists"), (Join-Path $PkgDir "config"), (Join-Path $PkgDir "bin\win") | Out-Null
    Set-Content -Path (Join-Path $PkgDir "VERSION") -Value $Ver -NoNewline
    Set-Content -Path (Join-Path $PkgDir "config\profile.args") -Value "--updated-profile-$Ver" -NoNewline
    if (-not $MissingRequired) {
        Set-Content -Path (Join-Path $PkgDir "bin\win\winws2.exe") -Value "mock-bin-$Ver" -NoNewline
    }
    Set-Content -Path (Join-Path $PkgDir "lists\user-bypass.txt") -Value "# default template should NOT overwrite user file"
    Set-Content -Path (Join-Path $PkgDir "lists\user-exclude.txt") -Value "# default template should NOT overwrite user file"
    Set-Content -Path (Join-Path $PkgDir "lists\domains-auto.txt") -Value "# default template should NOT overwrite learned domains"
    Set-Content -Path (Join-Path $PkgDir "logs-export.path") -Value "package-default-path"
    if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
    Compress-Archive -Path (Join-Path $PkgDir "*") -DestinationPath $ZipPath -Force
    $hash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($CorruptHash) { $hash = "0" * 64 }
    $leaf = Split-Path -Leaf $ZipPath
    Set-Content -Path $SumsPath -Value "$hash  $leaf"
}

try {
    # --- Test 1: SHA-256 mismatch aborts without modifying target install ---
    $inst1 = Join-Path $TestRoot "inst1"
    New-MockInstall -Dir $inst1 -Ver "1.3.4"
    $zip1 = Join-Path $TestRoot "NR-BREAK-v1.4.0-portable.zip"
    $sums1 = Join-Path $TestRoot "SHA256SUMS-bad.txt"
    New-MockPackage -PkgDir (Join-Path $TestRoot "pkg1") -ZipPath $zip1 -SumsPath $sums1 -Ver "1.4.0" -CorruptHash $true

    $threw = $false
    try {
        & $Updater -SkipService -RootDir $inst1 -LocalZip $zip1 -LocalSums $sums1 -TargetVersion "v1.4.0"
    } catch {
        $threw = ($_.Exception.Message -match "SHA-256 mismatch")
    }
    Assert-Eq $threw $true "Rejects archive with SHA-256 mismatch"
    Assert-Eq (Get-Content (Join-Path $inst1 "VERSION") -Raw).Trim() "1.3.4" "Target VERSION untouched on hash mismatch"

    # --- Test 2: Same version (1.4.0 vs v1.4.0) skips update without -Force ---
    $inst2 = Join-Path $TestRoot "inst2"
    New-MockInstall -Dir $inst2 -Ver "1.4.0"
    $zip2 = Join-Path $TestRoot "NR-BREAK-v1.4.0-good.zip"
    $sums2 = Join-Path $TestRoot "SHA256SUMS-good.txt"
    New-MockPackage -PkgDir (Join-Path $TestRoot "pkg2") -ZipPath $zip2 -SumsPath $sums2 -Ver "1.4.0" -CorruptHash $false

    & $Updater -SkipService -RootDir $inst2 -LocalZip $zip2 -LocalSums $sums2 -TargetVersion "v1.4.0"
    Assert-Eq (Get-Content (Join-Path $inst2 "config\profile.args") -Raw).Trim() "--original-profile" "Skips re-updating same version (1.4.0 vs v1.4.0)"

    # --- Test 3: Downgrade (1.5.0 -> 1.4.0) refused without -Force ---
    $inst3 = Join-Path $TestRoot "inst3"
    New-MockInstall -Dir $inst3 -Ver "1.5.0"
    & $Updater -SkipService -RootDir $inst3 -LocalZip $zip2 -LocalSums $sums2 -TargetVersion "v1.4.0"
    Assert-Eq (Get-Content (Join-Path $inst3 "VERSION") -Raw).Trim() "1.5.0" "Refuses downgrade without -Force"

    # --- Test 4: Valid upgrade 1.3.4 -> 1.4.0 preserves all user lists ---
    $inst4 = Join-Path $TestRoot "inst4"
    New-MockInstall -Dir $inst4 -Ver "1.3.4"
    & $Updater -SkipService -RootDir $inst4 -LocalZip $zip2 -LocalSums $sums2 -TargetVersion "v1.4.0"
    Assert-Eq (Get-Content (Join-Path $inst4 "VERSION") -Raw).Trim() "1.4.0" "Upgraded VERSION to 1.4.0"
    Assert-Eq (Get-Content (Join-Path $inst4 "config\profile.args") -Raw).Trim() "--updated-profile-1.4.0" "Updated managed config/profile.args"
    Assert-Eq (Get-Content (Join-Path $inst4 "lists\user-bypass.txt") -Raw).Trim() "my-custom-bypass.example" "Preserved lists/user-bypass.txt"
    Assert-Eq (Get-Content (Join-Path $inst4 "lists\user-exclude.txt") -Raw).Trim() "my-private-exclude.example" "Preserved lists/user-exclude.txt"
    Assert-Eq (Get-Content (Join-Path $inst4 "lists\domains-auto.txt") -Raw).Trim() "auto.example" "Preserved lists/domains-auto.txt"
    Assert-Eq (Get-Content (Join-Path $inst4 "logs-export.path") -Raw).Trim() "sentinel-export-path" "Preserved logs-export.path"

    # --- Test 5: Incomplete staging archive rejected before modifying install ---
    $inst5 = Join-Path $TestRoot "inst5"
    New-MockInstall -Dir $inst5 -Ver "1.3.4"
    $zip5 = Join-Path $TestRoot "NR-BREAK-v1.4.0-incomplete.zip"
    $sums5 = Join-Path $TestRoot "SHA256SUMS-inc.txt"
    New-MockPackage -PkgDir (Join-Path $TestRoot "pkg5") -ZipPath $zip5 -SumsPath $sums5 -Ver "1.4.0" -MissingRequired $true
    $threwInc = $false
    try {
        & $Updater -SkipService -RootDir $inst5 -LocalZip $zip5 -LocalSums $sums5 -TargetVersion "v1.4.0"
    } catch {
        $threwInc = ($_.Exception.Message -match "missing required file")
    }
    Assert-Eq $threwInc $true "Rejects incomplete archive during staging"
    Assert-Eq (Get-Content (Join-Path $inst5 "VERSION") -Raw).Trim() "1.3.4" "Target install untouched when staging fails"

    # --- Test 6: a copy-phase failure after modification must restore old files ---
    $inst6 = Join-Path $TestRoot "inst6"
    New-MockInstall -Dir $inst6 -Ver "1.3.4"
    $pkg6 = Join-Path $TestRoot "pkg6"
    $zip6 = Join-Path $TestRoot "NR-BREAK-v1.4.0-rollback.zip"
    $sums6 = Join-Path $TestRoot "SHA256SUMS-rollback.txt"
    New-MockPackage -PkgDir $pkg6 -ZipPath $zip6 -SumsPath $sums6 -Ver "1.4.0"
    Set-Content -Path (Join-Path $pkg6 "zzz-blocker.txt") -Value "managed file"
    Compress-Archive -Path (Join-Path $pkg6 "*") -DestinationPath $zip6 -Force
    $sum6 = (Get-FileHash -Path $zip6 -Algorithm SHA256).Hash.ToLowerInvariant()
    Set-Content -Path $sums6 -Value "$sum6  $(Split-Path -Leaf $zip6)"
    New-Item -ItemType Directory -Path (Join-Path $inst6 "zzz-blocker.txt") | Out-Null
    $threwCopy = $false
    try {
        & $Updater -SkipService -RootDir $inst6 -LocalZip $zip6 -LocalSums $sums6 -TargetVersion "1.4.0"
    } catch { $threwCopy = $_.Exception.Message -like "*Target path is a directory*" }
    Assert-Eq $threwCopy $true "Rejects copy-phase obstruction"
    Assert-Eq (Get-Content (Join-Path $inst6 "VERSION") -Raw).Trim() "1.3.4" "Restored VERSION after copy-phase failure"
    Assert-Eq (Get-Content (Join-Path $inst6 "bin\win\winws2.exe") -Raw).Trim() "mock-bin-1.3.4" "Restored binary after copy-phase failure"
    Assert-Eq (Get-Content (Join-Path $inst6 "config\profile.args") -Raw).Trim() "--original-profile" "Restored config after copy-phase failure"
    Assert-Eq (Get-Content (Join-Path $inst6 "lists\user-bypass.txt") -Raw).Trim() "my-custom-bypass.example" "User list retained after rollback"

    Write-Host ""
    Write-Host "[OK] All updater tests passed." -ForegroundColor Green
} finally {
    Remove-Item -Recurse -Force $TestRoot -ErrorAction SilentlyContinue
}
