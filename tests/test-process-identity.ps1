$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/process-identity.ps1')
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('nr-break-identity-' + [guid]::NewGuid().ToString('N'))
$own = Join-Path $fixture 'NR BREAK'
$foreign = Join-Path $fixture 'NR BREAK-other'
$alias = Join-Path $fixture 'RuntimeAlias'
$otherAlias = Join-Path $fixture 'ForeignAlias'
$inProc = $null
$outProc = $null
try {
    New-Item -ItemType Directory -Path $own,$foreign -Force | Out-Null
    $name = 'nr-fixture-' + [guid]::NewGuid().ToString('N').Substring(0,8)
    $filename = "$name.exe"
    $ownExe = Join-Path $own $filename
    $foreignExe = Join-Path $foreign $filename
    Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\cmd.exe') -Destination $ownExe
    Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\cmd.exe') -Destination $foreignExe
    New-Item -ItemType Junction -Path $alias -Target $own | Out-Null
    New-Item -ItemType Junction -Path $otherAlias -Target $foreign | Out-Null
    $aliasExe = Join-Path $alias $filename
    if (-not (Test-NrOwnPath -Path $ownExe -OwnerRoot $own)) { throw 'Long path not recognized.' }
    if (-not (Test-NrOwnPath -Path $aliasExe -OwnerRoot $own)) { throw 'Junction path not recognized.' }
    if (Test-NrOwnPath -Path $foreignExe -OwnerRoot $own) { throw 'Sibling prefix misclassified.' }
    if (Test-NrOwnPath -Path (Join-Path $otherAlias $filename) -OwnerRoot $own) { throw 'Foreign junction misclassified.' }
    if (Test-NrOwnPath -Path (Join-Path $own 'missing.exe') -OwnerRoot $own) { throw 'Missing path accepted.' }
    $fso = New-Object -ComObject Scripting.FileSystemObject
    $short = $fso.GetFolder($own).ShortPath
    if ($short -and $short -ne $own -and $short -match '~') {
        if (-not (Test-NrOwnPath -Path (Join-Path $short $filename) -OwnerRoot $own)) { throw '8.3 path not recognized.' }
        Write-Host 'PASS: actual 8.3 alias recognized.'
    } else {
        Write-Host 'NOT TESTED: fixture has no 8.3 alias; required on target hardware.'
    }
    # Two harmless, isolated process fixtures share a name; only the owned
    # process may be stopped even though the other directory shares its prefix.
    $inProc = Start-Process -FilePath $aliasExe -ArgumentList '/d /c ping -n 25 127.0.0.1 >nul' -PassThru -WindowStyle Hidden
    $outProc = Start-Process -FilePath $foreignExe -ArgumentList '/d /c ping -n 25 127.0.0.1 >nul' -PassThru -WindowStyle Hidden
    Start-Sleep -Milliseconds 500
    $owned = @(Get-NrOwnProcesses -OwnerRoot $own -Names @($name))
    if ($owned.Count -ne 1 -or $owned[0].Id -ne $inProc.Id) { throw 'Live process ownership mismatch.' }
    Stop-NrOwnProcesses -OwnerRoot $own -Names @($name)
    if (-not $inProc.WaitForExit(5000)) { throw 'Own process was not stopped.' }
    if ($outProc.HasExited) { throw 'Foreign fixture was stopped.' }
    Write-Host 'PASS: canonical long/junction paths, sibling boundary, missing path and live stop isolation.'
} finally {
    foreach ($proc in @($inProc,$outProc)) {
        if ($proc -and -not $proc.HasExited) { Stop-Process -InputObject $proc -Force -ErrorAction SilentlyContinue }
    }
    foreach ($junction in @($alias,$otherAlias)) {
        if (Test-Path -LiteralPath $junction) { & cmd.exe /d /c "rmdir `"$junction`"" 2>&1 | Out-Null }
    }
    Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue
}
