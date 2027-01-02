param(
    [switch]$ConfOnly,
    [switch]$NoAutostart,
    [switch]$ForceConflicts
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "process-identity.ps1")
$LogsDir = Join-Path $Root "logs"
$ListsDir = Join-Path $Root "lists"
New-Item -ItemType Directory -Force -Path $LogsDir, $ListsDir | Out-Null

# Ensure user-editable lists exist (REL-06)
foreach ($uf in @("user-bypass.txt", "user-exclude.txt", "domains-auto.txt")) {
    $p = Join-Path $ListsDir $uf
    if (-not (Test-Path $p)) {
        New-Item -ItemType File -Force -Path $p | Out-Null
    }
}

# Rotate logs > 5 MB (keep 3 backups) and cap domains-auto.txt at 5000 lines (REL-07)
function Invoke-LogRotate {
    param([string]$Path, [int64]$MaxBytes = 5242880, [int]$Keep = 3)
    if (-not (Test-Path $Path)) { return }
    try {
        if ((Get-Item $Path).Length -gt $MaxBytes) {
            for ($i = $Keep; $i -ge 2; $i--) {
                $prev = "$Path.$($i - 1)"
                $curr = "$Path.$i"
                if (Test-Path $prev) { Move-Item -Force $prev $curr -ErrorAction SilentlyContinue }
            }
            Move-Item -Force $Path "$Path.1" -ErrorAction SilentlyContinue
        }
    } catch {}
}

Invoke-LogRotate (Join-Path $LogsDir "hostlist-auto.log")
Invoke-LogRotate (Join-Path $LogsDir "winws2.log")
Invoke-LogRotate (Join-Path $Root "_cache\tor\tor.log")

$AutoTxt = Join-Path $ListsDir "domains-auto.txt"
if (Test-Path $AutoTxt) {
    try {
        $autoLines = @(Get-Content $AutoTxt -ErrorAction SilentlyContinue)
        if ($autoLines.Count -gt 5000) {
            $Utf8NoBomTmp = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllLines($AutoTxt, $autoLines[-5000..-1], $Utf8NoBomTmp)
        }
    } catch {}
}

# Enforce strict ACLs for LocalSystem service safety (SEC-01)
if (-not $ConfOnly) {
    $null = & icacls.exe $Root /inheritance:r /grant:r "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-32-545:(OI)(CI)RX" 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to apply secure ACLs on $Root (run as Administrator)."
    }
    $aclOut = (& icacls.exe (Join-Path $Root "bin\win\winws2.exe") 2>&1) -join "`n"
    if ($aclOut -match 'S-1-5-32-545:\([^)]*[WMF]|Users:\([^)]*[WMF]|Authenticated Users:\([^)]*[WMF]') {
        throw "Insecure ACL detected on $Root\bin\win\winws2.exe. Aborting service install."
    }
}

# Resolve space-free path for winws2 @conf (REL-02)
$RootSafe = $Root.Replace("\", "/")
try {
    $fso = New-Object -ComObject Scripting.FileSystemObject
    $sp = $fso.GetFolder($Root).ShortPath
    if ($sp) { $RootSafe = $sp.Replace("\", "/") }
} catch {}

if ($RootSafe -match '\s') {
    $Junction = Join-Path $env:ProgramData 'NR-BREAK-Runtime'
    $entry = Get-Item -LiteralPath $Junction -Force -ErrorAction SilentlyContinue
    if ($entry) {
        $base = Get-NrCanonicalPath $Root
        $target = Get-NrCanonicalPath $Junction
        if ($entry.LinkType -ne 'Junction' -or -not $base -or -not $target -or -not [string]::Equals($base, $target, [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Runtime junction is not owned by this installation; refusing to replace it.'
        }
    } else {
        & cmd.exe /d /c "mklink /J `"$Junction`" `"$Root`"" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Could not create runtime junction.' }
    }
    if ((Test-Path $Junction) -and (Test-Path "$Junction\bin\win\winws2.exe")) {
        $null = & icacls.exe $Junction /L /inheritance:r /grant:r "*S-1-5-18:F" "*S-1-5-32-544:F" "*S-1-5-32-545:RX" 2>&1
        $RootSafe = $Junction.Replace("\", "/")
    } else {
        throw "Install path '$Root' contains spaces and 8.3 short names / junction fallback failed."
    }
}

$TemplatePath = Join-Path $Root "config\profile.args"
if (-not (Test-Path $TemplatePath)) {
    throw "Profile template not found: $TemplatePath"
}

$Conf = Join-Path $Root "winws2.conf"
$ConfSafe = "$RootSafe/winws2.conf"
$Exe = Join-Path $Root "bin\win\winws2.exe"
$ExeSafe = ($RootSafe.Replace("/", "\")) + "\bin\win\winws2.exe"

if (-not (Test-Path $Exe)) {
    throw "winws2.exe not found at $Exe"
}

$ArgsList = @(Get-Content $TemplatePath -Encoding UTF8 | Where-Object { $_.Trim() -ne "" } | ForEach-Object { $_.Replace("{{ROOT}}", $RootSafe) })
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllLines($Conf, $ArgsList, $Utf8NoBom)

# Validate generated config with winws2 --dry-run before touching service (REL-02)
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$dryOut = & $Exe "@$ConfSafe" --dry-run 2>&1
$dryCode = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($dryCode -ne 0) {
    $errText = ($dryOut | Select-Object -Last 8) -join "`n"
    throw "winws2 --dry-run validation failed:`n$errText"
}

if ($ConfOnly) {
    exit 0
}

$ErrorActionPreference = "Continue"
if ($ForceConflicts) {
    $ErrorActionPreference = "Stop"
    $Conflicts = @("zapret", "GoodByeDPI", "ByeDPI", "Amnezia VPN (tunnel)", "AmneziaVPNSplitTunnel", "HappService", "AmneziaWG*")
    $services = @(Get-Service -Name $Conflicts -ErrorAction SilentlyContinue)
    $services += @(Get-Service -DisplayName "Amnezia VPN (tunnel)" -ErrorAction SilentlyContinue)
    $services | Where-Object { $_.Status -eq "Running" } | Sort-Object Name -Unique | ForEach-Object {
        Stop-Service -InputObject $_ -ErrorAction Stop
        $_.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Stopped, [TimeSpan]::FromSeconds(10))
    }
    # An adapter-only conflict cannot safely be resolved by guessing a service or disabling the adapter.
    $upVpn = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
        $_.Status -eq "Up" -and ($_.Name -like "*Amnezia*" -or $_.InterfaceDescription -like "*Amnezia*")
    }
    if ($upVpn) { throw "Amnezia VPN adapter is still active. Disconnect the tunnel manually before starting NR-BREAK." }
    $ErrorActionPreference = "Continue"
}

# Stop this installation's service and only unload an unused shared driver.
Stop-NrDpi -OwnerRoot $Root

$StartMode = if ($NoAutostart) { "demand" } else { "auto" }
$BinPath = "$ExeSafe @$ConfSafe"
$null = & sc.exe query "win-dpi-bypass" 2>&1
if ($LASTEXITCODE -eq 0) {
    $scOut = & sc.exe config "win-dpi-bypass" binPath= $BinPath DisplayName= "NR-BREAK DPI Bypass" start= $StartMode 2>&1
} else {
    $scOut = & sc.exe create "win-dpi-bypass" binPath= $BinPath DisplayName= "NR-BREAK DPI Bypass" start= $StartMode 2>&1
}
if ($LASTEXITCODE -ne 0) {
    throw "sc.exe create/config failed ($LASTEXITCODE): $($scOut -join ' ')"
}
& sc.exe failure "win-dpi-bypass" reset= 60 actions= restart/5000/restart/5000/restart/5000 2>&1 | Out-Null
& sc.exe start "win-dpi-bypass" 2>&1 | Out-Null

$Started = $false
for ($i = 0; $i -lt 10; $i++) {
    Start-Sleep -Milliseconds 500
    $svcObj = Get-Service -Name "win-dpi-bypass" -ErrorAction SilentlyContinue
    if ($svcObj -and $svcObj.Status -eq "Running") {
        $Started = $true
        break
    }
}

& sc.exe query "win-dpi-bypass"
if (-not $Started) {
    Write-Error "Failed to start win-dpi-bypass service."
    exit 1
}
