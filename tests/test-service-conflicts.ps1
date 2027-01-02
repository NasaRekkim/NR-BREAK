$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/service-conflicts.ps1')

function Assert-True($condition, [string]$message) {
    if (-not $condition) { throw $message }
}
function New-TestService($name, $type, $status = 'Running', $displayName = $name) {
    [pscustomobject]@{ Name = $name; DisplayName = $displayName; ServiceType = $type; Status = $status }
}

$idle = @(
    (New-TestService 'AmneziaVPN-service' 'Win32OwnProcess'),
    (New-TestService 'AmneziaVPNSplitTunnel' 'KernelDriver'),
    (New-TestService 'Amnezia VPN (tunnel)' 'Win32OwnProcess' 'Stopped')
)
$down = [pscustomobject]@{ Name = 'AmneziaWG'; InterfaceDescription = 'Amnezia'; Status = 'Disconnected' }
Assert-True (@(Resolve-NrConflicts -Services $idle -Adapters @($down)).Count -eq 0) 'Idle Amnezia daemon/driver reported as conflict'
$up = [pscustomobject]@{ Name = 'AmneziaWG'; InterfaceDescription = 'Amnezia'; Status = 'Up' }
$active = @(Resolve-NrConflicts -Services $idle -Adapters @($up))
Assert-True ($active.Count -eq 1 -and $active[0].Kind -eq 'VPN') 'Active adapter not classified as manual VPN conflict'
$activeSvc = New-TestService 'vpn-service' 'Win32OwnProcess' 'Running' 'Amnezia VPN (tunnel)'
$vpn = @(Resolve-NrConflicts -Services @($activeSvc) -Adapters @())
Assert-True ($vpn.Count -eq 1 -and $vpn[0].Kind -eq 'VPN') 'Active display-name tunnel not classified'
$wg = @(Resolve-NrConflicts -Services @((New-TestService 'AmneziaWG-test' 'Win32OwnProcess')) -Adapters @())
Assert-True ($wg.Count -eq 1 -and $wg[0].Kind -eq 'VPN') 'Active AmneziaWG service not classified'
$driver = @(Resolve-NrConflicts -Services @((New-TestService 'zapret' 'KernelDriver')) -Adapters @())
Assert-True ($driver.Count -eq 1 -and $driver[0].Kind -eq 'Manual') 'Kernel driver was classified as stoppable'

# All following stop and wait operations are mocked; no real service or network is changed.
$script:stopCalls = 0
$script:waitCalls = 0
function Stop-Service {
    param($InputObject, [switch]$NoWait, $ErrorAction)
    if (-not $NoWait) { throw 'Stop-Service did not receive -NoWait' }
    $script:stopCalls++
}
$ordinary = New-TestService 'zapret' 'Win32OwnProcess'
$ordinary | Add-Member -MemberType ScriptMethod -Name WaitForStatus -Value {
    param($status, $timeout)
    if ([string]$status -ne 'Stopped' -or $timeout.TotalSeconds -ne 10) { throw 'Unexpected stop deadline' }
    $script:waitCalls++
    throw [TimeoutException]::new('fixture timeout')
}
$timeout = $false
try { Stop-NrConflictService -Service $ordinary } catch { $timeout = $_.Exception.Message -like '*within 10 seconds*' }
Assert-True ($timeout -and $script:stopCalls -eq 1 -and $script:waitCalls -eq 1) 'Timeout not handled'
$refused = $false
try { Stop-NrConflictService -Service $idle[1] } catch { $refused = $true }
Assert-True ($refused -and $script:stopCalls -eq 1) 'Kernel driver stop attempted'

function Get-NrConflicts { $script:fixtureConflicts }
$script:fixtureConflicts = @(Resolve-NrConflicts -Services $idle -Adapters @($down))
Confirm-NrConflicts -ForceConflicts
Assert-True ($script:stopCalls -eq 1) 'Idle VPN touched by ForceConflicts'
$script:fixtureConflicts = $active
$refused = $false
try { Confirm-NrConflicts -ForceConflicts } catch { $refused = $_.Exception.Message -like '*manually*' }
Assert-True ($refused -and $script:stopCalls -eq 1) 'Force option attempted to disconnect VPN'
$script:fixtureConflicts = @(Resolve-NrConflicts -Services @($ordinary) -Adapters @())
$refused = $false
try { Confirm-NrConflicts } catch { $refused = $_.Exception.Message -like 'CONFLICTS:*' }
Assert-True ($refused -and $script:stopCalls -eq 1) 'Ordinary conflict stopped without consent'
Write-Host 'PASS: idle VPN ignored, active VPN/driver manual-only, ordinary service consent and bounded stop tested (mocked).'
