# Windows process ownership: resolve the existing object, never compare raw path prefixes.
param(
    [Alias('Root')][string]$InstalledRoot,
    [ValidateSet('None','StopDpi','PreInstall','PreUninstall','RemoveService','GatewayStop','GatewayStatus')][string]$Action = 'None'
)

function Get-NrCanonicalPath {
    param([string]$Path)
    if (-not $Path -or -not [IO.Path]::IsPathRooted($Path)) { return $null }
    try {
        if (-not ('NrBreak.NativePath' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;
namespace NrBreak {
    public static class NativePath {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
        private static extern SafeFileHandle CreateFileW(string path, uint access, uint share,
            IntPtr security, uint creation, uint flags, IntPtr template);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
        private static extern uint GetFinalPathNameByHandleW(SafeFileHandle h, StringBuilder path,
            uint length, uint flags);
        public static string Resolve(string path) {
            using (var h = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
                if (h.IsInvalid) return null;
                var buffer = new StringBuilder(32768);
                uint length = GetFinalPathNameByHandleW(h, buffer, (uint)buffer.Capacity, 0);
                if (length == 0 || length >= buffer.Capacity) return null;
                return buffer.ToString();
            }
        }
    }
}
'@
        }
        $resolved = [NrBreak.NativePath]::Resolve($Path)
        if ($resolved) { return $resolved.TrimEnd('\') }
    } catch {}
    return $null
}

function Test-NrOwnPath {
    param([string]$Path, [string]$OwnerRoot)
    $base = Get-NrCanonicalPath $OwnerRoot
    $candidate = Get-NrCanonicalPath $Path
    if (-not $base -or -not $candidate) { return $false }
    # The separator prevents sibling paths such as NR-BREAK-other from matching.
    return $candidate.StartsWith($base + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Get-NrOwnProcesses {
    param([string]$OwnerRoot, [string[]]$Names)
    Get-Process -Name $Names -ErrorAction SilentlyContinue | Where-Object {
        Test-NrOwnPath -Path $_.Path -OwnerRoot $OwnerRoot
    }
}

function Stop-NrOwnProcesses {
    param([string]$OwnerRoot, [string[]]$Names)
    foreach ($proc in @(Get-NrOwnProcesses -OwnerRoot $OwnerRoot -Names $Names)) {
        # Recheck the process object's path before killing it.
        if (Test-NrOwnPath -Path $proc.Path -OwnerRoot $OwnerRoot) {
            Stop-Process -InputObject $proc -Force -ErrorAction SilentlyContinue
        }
    }
    for ($i = 0; $i -lt 20; $i++) {
        if (@(Get-NrOwnProcesses -OwnerRoot $OwnerRoot -Names $Names).Count -eq 0) { return }
        Start-Sleep -Milliseconds 250
    }
    throw 'One or more NR-BREAK processes did not stop.'
}

function Test-NrKnownWinDivertConsumers {
    # Never unload the shared driver while a known consumer is present, even
    # when its path is inaccessible (fail closed) or it belongs to NR-BREAK.
    return @(Get-Process -Name @('winws','winws2','goodbyedpi','byedpi') -ErrorAction SilentlyContinue).Count -gt 0
}

function Stop-NrWinDivertIfUnused {
    param([switch]$Delete)
    if (Test-NrKnownWinDivertConsumers) {
        Write-Warning 'WinDivert retained: a known consumer is still running.'
        return
    }
    try {
        $driver = Get-CimInstance -ClassName Win32_SystemDriver -Filter "Name='WinDivert'" -ErrorAction Stop
    } catch {
        Write-Warning 'WinDivert retained: driver state could not be queried.'
        return
    }
    if (-not $driver) { return }
    if ($driver.State -ne 'Stopped') {
        & sc.exe stop WinDivert 2>&1 | Out-Null
        $code = $LASTEXITCODE
        if ($code -ne 0 -and $code -ne 1062) {
            throw "WinDivert stop was not accepted (sc.exe exit $code); driver retained."
        }
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 250
            $driver = Get-CimInstance -ClassName Win32_SystemDriver -Filter "Name='WinDivert'" -ErrorAction Stop
            if (-not $driver -or $driver.State -eq 'Stopped') { break }
        }
        if ($driver -and $driver.State -ne 'Stopped') { throw 'WinDivert did not stop; driver retained.' }
    }
    if ($Delete -and $driver -and -not (Test-NrKnownWinDivertConsumers)) {
        & sc.exe delete WinDivert 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 1060 -and $LASTEXITCODE -ne 1072) {
            throw 'WinDivert deletion was not accepted.'
        }
    }
}

function Stop-NrDpi {
    param([string]$OwnerRoot, [switch]$DisableAutostart, [switch]$Delete)
    $svc = Get-Service -Name 'win-dpi-bypass' -ErrorAction SilentlyContinue
    $owned = @(Get-NrOwnProcesses -OwnerRoot $OwnerRoot -Names @('winws2'))
    if (-not $svc -and $owned.Count -eq 0) {
        # Clean install / previously removed service: no basis to touch a shared driver.
        return
    }
    if ($svc) {
        if ($DisableAutostart) {
            & sc.exe config win-dpi-bypass start= demand 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Could not disable NR-BREAK service autostart.' }
        }
        if ($svc.Status -ne 'Stopped') {
            & sc.exe stop win-dpi-bypass 2>&1 | Out-Null
            $code = $LASTEXITCODE
            if ($code -ne 0 -and $code -ne 1060 -and $code -ne 1062) { throw "NR-BREAK service stop was not accepted ($code)." }
            for ($i = 0; $i -lt 20; $i++) {
                $svc = Get-Service -Name 'win-dpi-bypass' -ErrorAction SilentlyContinue
                if (-not $svc -or $svc.Status -eq 'Stopped') { break }
                Start-Sleep -Milliseconds 250
            }
        }
    }
    Stop-NrOwnProcesses -OwnerRoot $OwnerRoot -Names @('winws2')
    for ($i = 0; $i -lt 20; $i++) {
        $svc = Get-Service -Name 'win-dpi-bypass' -ErrorAction SilentlyContinue
        if (-not $svc -or $svc.Status -eq 'Stopped') { break }
        Start-Sleep -Milliseconds 250
    }
    if ($svc -and $svc.Status -ne 'Stopped') { throw 'NR-BREAK service did not stop.' }
    if ($Delete -and $svc) {
        & sc.exe delete win-dpi-bypass 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 1060 -and $LASTEXITCODE -ne 1072) {
            throw 'NR-BREAK service deletion was not accepted.'
        }
    }
    Stop-NrWinDivertIfUnused -Delete:$Delete
}

function Remove-NrOwnedRuntimeJunction {
    param([string]$OwnerRoot)
    $junction = Join-Path $env:ProgramData 'NR-BREAK-Runtime'
    $entry = Get-Item -LiteralPath $junction -Force -ErrorAction SilentlyContinue
    if (-not $entry -or $entry.LinkType -ne 'Junction') { return }
    $target = Get-NrCanonicalPath $junction
    $base = Get-NrCanonicalPath $OwnerRoot
    if ($target -and $base -and [string]::Equals($target, $base, [StringComparison]::OrdinalIgnoreCase)) {
        & cmd.exe /d /c "rmdir `"$junction`"" 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Could not remove the owned runtime junction.' }
    }
}

if ($Action -ne 'None') {
    $ErrorActionPreference = 'Stop'
    if (-not $InstalledRoot) { throw 'Root is required.' }
    switch ($Action) {
        'StopDpi' { Stop-NrDpi -OwnerRoot $InstalledRoot -DisableAutostart }
        'RemoveService' { Stop-NrDpi -OwnerRoot $InstalledRoot -Delete; Remove-NrOwnedRuntimeJunction -OwnerRoot $InstalledRoot }
        'PreInstall' {
            Stop-NrDpi -OwnerRoot $InstalledRoot
            Stop-NrOwnProcesses -OwnerRoot $InstalledRoot -Names @('tor','lyrebird','snowflake-client','nr-break')
        }
        'PreUninstall' {
            Stop-NrDpi -OwnerRoot $InstalledRoot -Delete
            Stop-NrOwnProcesses -OwnerRoot $InstalledRoot -Names @('tor','lyrebird','snowflake-client','nr-break')
            Remove-NrOwnedRuntimeJunction -OwnerRoot $InstalledRoot
        }
        'GatewayStop' {
            Stop-NrOwnProcesses -OwnerRoot (Join-Path $InstalledRoot '_cache\tor') -Names @('tor','lyrebird','snowflake-client')
        }
        'GatewayStatus' {
            if (@(Get-NrOwnProcesses -OwnerRoot (Join-Path $InstalledRoot '_cache\tor') -Names @('tor')).Count -gt 0) { 'YES' }
        }
    }
}
