# Shared, read-only conflict classification and explicitly authorized service stop.
param([switch]$ListOnly)

function Resolve-NrConflicts {
    param([object[]]$Services, [object[]]$Adapters)
    foreach ($svc in $Services) {
        if ($svc.Status -eq 'Stopped') { continue }
        # The idle daemon and split tunnel kernel driver are not evidence of an active VPN.
        if ($svc.Name -in @('AmneziaVPN-service','AmneziaVPNSplitTunnel')) { continue }
        if ($svc.Name -eq 'Amnezia VPN (tunnel)' -or $svc.DisplayName -eq 'Amnezia VPN (tunnel)' -or $svc.Name -like 'AmneziaWG*') {
            [pscustomobject]@{ Kind = 'VPN'; Name = $svc.Name; Service = $svc }
        } elseif ($svc.Name -in @('zapret','GoodByeDPI','ByeDPI','HappService')) {
            # Never stop a kernel driver or a pending/unknown service automatically.
            $isWin32 = ([string]$svc.ServiceType -match 'Win32OwnProcess|Win32ShareProcess')
            $kind = if ($isWin32 -and $svc.Status -eq 'Running') { 'Service' } else { 'Manual' }
            [pscustomobject]@{ Kind = $kind; Name = $svc.Name; Service = $svc }
        }
    }
    foreach ($adapter in $Adapters) {
        if ($adapter.Status -eq 'Up' -and ($adapter.Name -like '*Amnezia*' -or $adapter.InterfaceDescription -like '*Amnezia*')) {
            [pscustomobject]@{ Kind = 'VPN'; Name = 'AmneziaVPN (active adapter)'; Service = $null }
            break
        }
    }
}

function Get-NrConflicts {
    # Query failures must not be interpreted as "no conflicts".
    $services = @(Get-Service -ErrorAction Stop)
    $adapters = @(Get-NetAdapter -ErrorAction Stop)
    Resolve-NrConflicts -Services $services -Adapters $adapters
}

function Stop-NrConflictService {
    param([Parameter(Mandatory=$true)]$Service)
    $ErrorActionPreference = 'Stop'
    if ($Service.Name -notin @('zapret','GoodByeDPI','ByeDPI','HappService') -or
        [string]$Service.ServiceType -notmatch 'Win32OwnProcess|Win32ShareProcess' -or
        $Service.Status -ne 'Running') {
        throw 'Refusing to automatically stop a VPN, kernel driver or unrecognized service.'
    }
    Stop-Service -InputObject $Service -NoWait -ErrorAction Stop
    try {
        $Service.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Stopped, [TimeSpan]::FromSeconds(10))
    } catch {
        throw "Service '$($Service.Name)' did not reach Stopped within 10 seconds. Stop it manually before starting NR-BREAK."
    }
}

function Confirm-NrConflicts {
    param([switch]$ForceConflicts)
    $conflicts = @(Get-NrConflicts)
    $manual = @($conflicts | Where-Object { $_.Kind -ne 'Service' })
    if ($manual.Count) {
        throw "Active VPN or manually managed conflict: $($manual.Name -join ', '). Disconnect/stop it manually before starting NR-BREAK."
    }
    if ($conflicts.Count -and -not $ForceConflicts) {
        throw "CONFLICTS:$($conflicts.Name -join ', ')"
    }
    foreach ($conflict in $conflicts) {
        Stop-NrConflictService -Service $conflict.Service
    }
    # Recheck after stopping, including any VPN that became active in the meantime.
    $remaining = @(Get-NrConflicts)
    if ($remaining.Count) { throw "Conflicts remain: $($remaining.Name -join ', '). Start canceled." }
}

if ($ListOnly) {
    $ErrorActionPreference = 'Stop'
    Get-NrConflicts | ForEach-Object { "$($_.Kind):$($_.Name)" } | Select-Object -Unique
}
