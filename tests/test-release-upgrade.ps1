param([Parameter(Mandatory=$true)][string]$CandidateDir)
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted') { throw 'Only run this test in a disposable GitHub-hosted Windows VM' }
$RepoRoot = Split-Path -Parent $PSScriptRoot
$Repo = 'NasaRekkim/NR-BREAK'
$PreviousTag = 'v2.0.0'
$Version = (Get-Content (Join-Path $RepoRoot 'VERSION') -Raw).Trim()
$CandidateDir = (Resolve-Path -LiteralPath $CandidateDir).Path
$TempRoot = Join-Path $env:SystemDrive ("NR-BREAK-UPGRADE-CI-" + [guid]::NewGuid().ToString('N'))
$OldDist = Join-Path $TempRoot 'old-dist'
$InstallDir = Join-Path $TempRoot 'installed'
$Portable = Join-Path $TempRoot 'portable'
$Rollback = Join-Path $TempRoot 'rollback'
$Uninstaller = Join-Path $InstallDir 'uninstall.exe'
New-Item -ItemType Directory -Path $OldDist -Force | Out-Null

function Invoke-Native {
    param([string]$File, [string[]]$Arguments)
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$File failed with exit code $LASTEXITCODE" }
}
function Invoke-Installer {
    param([string]$File, [string[]]$Arguments)
    $proc = Start-Process -FilePath $File -ArgumentList $Arguments -Wait -PassThru
    if ($proc.ExitCode -ne 0) { throw "$File returned exit code $($proc.ExitCode)" }
}
function Select-Installer {
    param([string]$Directory)
    $files = @(Get-ChildItem -LiteralPath $Directory -Filter '*setup.exe' -File)
    if ($files.Count -ne 1) { throw "Expected one NSIS setup executable in $Directory, got $($files.Count)" }
    return $files[0].FullName
}
function Assert-Equal {
    param($Actual, $Expected, [string]$Label)
    if ($Actual -ne $Expected) { throw "$Label : expected '$Expected', got '$Actual'" }
    Write-Host "[PASS] $Label"
}
function Assert-Asset {
    param([string]$Path, [string]$Sums, [string]$Ref, [string]$SourceDigest = '')
    $leaf = Split-Path -Leaf $Path
    $sumEntries = @()
    foreach ($line in (Get-Content -LiteralPath $Sums)) {
        if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$' -and $Matches[2] -ceq $leaf) {
            # $Matches is a built-in PowerShell variable populated by -match.
            $foundHash = $Matches[1].ToLowerInvariant()
            $sumEntries += $foundHash
        }
    }
    if ($sumEntries.Count -ne 1) { throw "Expected one checksum for $leaf" }
    Assert-Equal ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()) $sumEntries[0] "SHA256 $leaf"
    $arguments = @('attestation','verify',$Path,'--repo',$Repo,'--signer-workflow',"$Repo/.github/workflows/release.yml",'--source-ref',$Ref,'--deny-self-hosted-runners')
    if ($SourceDigest) { $arguments += @('--source-digest',$SourceDigest) }
    Invoke-Native 'gh.exe' $arguments
}
function Set-Sentinels {
    param([string]$Root)
    foreach ($list in @('user-bypass','user-exclude','domains-auto')) {
        Set-Content -LiteralPath (Join-Path $Root "lists/$list.txt") -Value "$list-ci-sentinel.invalid" -Encoding ASCII
    }
    Set-Content -LiteralPath (Join-Path $Root 'logs-export.path') -Value 'ci-logpath-sentinel' -Encoding ASCII
}
function Assert-Sentinels {
    param([string]$Root)
    foreach ($list in @('user-bypass','user-exclude','domains-auto')) {
        Assert-Equal ((Get-Content -LiteralPath (Join-Path $Root "lists/$list.txt") -Raw).Trim()) "$list-ci-sentinel.invalid" "$list preserved"
    }
    Assert-Equal ((Get-Content -LiteralPath (Join-Path $Root 'logs-export.path') -Raw).Trim()) 'ci-logpath-sentinel' 'logs-export.path preserved'
}
function Assert-Version {
    param([string]$Root, [string]$Expected)
    Assert-Equal ((Get-Content -LiteralPath (Join-Path $Root 'VERSION') -Raw).Trim()) $Expected "Installed version $Expected"
}

try {
    # Old release provenance is verified before execution or extraction.
    Invoke-Native 'gh.exe' @('release','download',$PreviousTag,'--repo',$Repo,'--dir',$OldDist,'--pattern','*setup.exe','--pattern',"NR-BREAK-$PreviousTag-portable.zip",'--pattern','SHA256SUMS.txt')
    $oldSetup = Select-Installer $OldDist
    $oldZip = Join-Path $OldDist "NR-BREAK-$PreviousTag-portable.zip"
    $oldSums = Join-Path $OldDist 'SHA256SUMS.txt'
    $newSetup = Select-Installer $CandidateDir
    $newZip = Join-Path $CandidateDir "NR-BREAK-v$Version-portable.zip"
    $newSums = Join-Path $CandidateDir 'SHA256SUMS.txt'
    foreach ($asset in @($oldSetup,$oldZip)) { Assert-Asset $asset $oldSums "refs/tags/$PreviousTag" }
    foreach ($asset in @($newSetup,$newZip)) { Assert-Asset $asset $newSums $env:GITHUB_REF $env:GITHUB_SHA }

    # Actual old NSIS -> new NSIS upgrade, no live filtering service.
    Invoke-Installer $oldSetup @('/S',"/D=$InstallDir")
    Assert-Version $InstallDir '2.0.0'
    Set-Sentinels $InstallDir
    Invoke-Installer $newSetup @('/S',"/D=$InstallDir")
    Assert-Version $InstallDir $Version
    Assert-Sentinels $InstallDir
    Invoke-Installer $Uninstaller @('/S')
    Start-Sleep -Seconds 3
    if (Test-Path (Join-Path $InstallDir 'nr-break.exe')) { throw 'Application remains after uninstall' }

    # Actual old portable -> new portable using the revised, verified updater.
    Expand-Archive -Path $oldZip -DestinationPath $Portable
    Assert-Version $Portable '2.0.0'
    Set-Sentinels $Portable
    $updater = Join-Path $RepoRoot 'scripts/update.ps1'
    & $updater -SkipService -RootDir $Portable -LocalZip $newZip -LocalSums $newSums -TargetVersion $Version
    Assert-Version $Portable $Version
    Assert-Sentinels $Portable
    $ExpectedTree = Join-Path $TempRoot 'candidate-expanded'
    Expand-Archive -Path $newZip -DestinationPath $ExpectedTree
    foreach ($rel in @('NR-BREAK.exe','VERSION','bin/win/winws2.exe','config/profile.args','scripts/update.ps1')) {
        Assert-Equal ((Get-FileHash -LiteralPath (Join-Path $Portable $rel)).Hash) ((Get-FileHash -LiteralPath (Join-Path $ExpectedTree $rel)).Hash) "Updated file matches package: $rel"
    }

    # Deliberately obstruct a late staged file on an independent old portable tree.
    Expand-Archive -Path $oldZip -DestinationPath $Rollback
    Set-Sentinels $Rollback
    $rollbackHash = (Get-FileHash -LiteralPath (Join-Path $Rollback 'NR-BREAK.exe')).Hash
    $before = (Get-FileHash -LiteralPath (Join-Path $Rollback 'VERSION')).Hash
    $lastFile = Get-ChildItem -LiteralPath $ExpectedTree -Recurse -File | Where-Object { $_.Name -notin @('VERSION','NR-BREAK.exe','user-bypass.txt','user-exclude.txt','domains-auto.txt','logs-export.path') } | Sort-Object FullName | Select-Object -Last 1
    $rel = $lastFile.FullName.Substring($ExpectedTree.Length).TrimStart('\','/')
    $blocker = Join-Path $Rollback $rel
    if (Test-Path -LiteralPath $blocker -PathType Leaf) { Remove-Item -LiteralPath $blocker -Force }
    New-Item -ItemType Directory -Path $blocker -Force | Out-Null
    $failed = $false
    try {
        & $updater -SkipService -RootDir $Rollback -LocalZip $newZip -LocalSums $newSums -TargetVersion $Version
    } catch { $failed = $_.Exception.Message -like '*Target path is a directory*' }
    Assert-Equal $failed $true 'Obstructed update rejected'
    Assert-Equal ((Get-FileHash -LiteralPath (Join-Path $Rollback 'NR-BREAK.exe')).Hash) $rollbackHash 'Old application hash restored'
    Assert-Equal ((Get-FileHash -LiteralPath (Join-Path $Rollback 'VERSION')).Hash) $before 'Old version hash restored'
    Assert-Sentinels $Rollback
    Write-Host '[PASS] verified NSIS upgrade, portable upgrade, and real-package rollback (service not started)'
} finally {
    if (Test-Path $Uninstaller) { Start-Process -FilePath $Uninstaller -ArgumentList '/S' -Wait -ErrorAction SilentlyContinue }
    Remove-Item -Recurse -Force -LiteralPath $TempRoot -ErrorAction SilentlyContinue
}
