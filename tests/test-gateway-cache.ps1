$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/gateway-cache.ps1')
$root = Join-Path ([IO.Path]::GetTempPath()) ("nr-break-tor-cache-" + [guid]::NewGuid().ToString('N'))
$fixture = Join-Path $root 'fixture'
$cache = Join-Path $root 'cache'
$archive = Join-Path $root 'bundle.tar.gz'
try {
    foreach ($path in @('tor/pluggable_transports','data','docs')) {
        New-Item -ItemType Directory -Force -Path (Join-Path $fixture $path) | Out-Null
    }
    foreach ($path in @('tor/tor.exe','tor/pluggable_transports/lyrebird.exe','data/geoip','data/geoip6','data/torrc-defaults','docs/tor.txt')) {
        Set-Content -LiteralPath (Join-Path $fixture $path) -Value "fixture-$path" -Encoding ASCII
    }
    & tar.exe -czf $archive -C $fixture tor data docs
    if ($LASTEXITCODE -ne 0) { throw 'fixture archived incorrectly' }
    $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    New-Item -ItemType Directory -Force -Path (Join-Path $cache 'data') | Out-Null
    $imported = Join-Path $cache 'official.tar.gz'
    Import-NrVerifiedTorBundle -Source $archive -Archive $imported -ExpectedSha256 $hash
    if ((Get-FileHash -LiteralPath $imported -Algorithm SHA256).Hash -ne $hash) { throw 'import digest mismatch' }
    # Reimport from the cache itself and replace an invalid existing archive.
    Import-NrVerifiedTorBundle -Source $imported -Archive $imported -ExpectedSha256 $hash
    Set-Content -LiteralPath $imported -Value 'old corrupt cache'
    Import-NrVerifiedTorBundle -Source $archive -Archive $imported -ExpectedSha256 $hash
    if ((Get-FileHash -LiteralPath $imported -Algorithm SHA256).Hash -ne $hash) { throw 'invalid old cache was not replaced' }
    Set-Content -LiteralPath (Join-Path $cache 'data/user-state') -Value 'preserve'
    Install-VerifiedTorCache -Archive $archive -Destination $cache -ExpectedSha256 $hash
    Set-Content -LiteralPath (Join-Path $cache 'tor/tor.exe') -Value 'tampered'
    Set-Content -LiteralPath (Join-Path $cache 'tor/unexpected.dll') -Value 'unexpected'
    Install-VerifiedTorCache -Archive $archive -Destination $cache -ExpectedSha256 $hash
    if ((Get-Content -LiteralPath (Join-Path $cache 'tor/tor.exe') -Raw).Trim() -ne 'fixture-tor/tor.exe') { throw 'cache executable was not refreshed' }
    if (Test-Path -LiteralPath (Join-Path $cache 'tor/unexpected.dll')) { throw 'stale binary survived' }
    if ((Get-Content -LiteralPath (Join-Path $cache 'data/user-state') -Raw).Trim() -ne 'preserve') { throw 'Tor state was not preserved' }
    Add-Content -LiteralPath $archive -Value 'tampered'
    $rejectedImport = $false
    try { Import-NrVerifiedTorBundle -Source $archive -Archive $imported -ExpectedSha256 $hash } catch { $rejectedImport = $_.Exception.Message -like '*SHA-256 mismatch*' }
    if (-not $rejectedImport) { throw 'tampered local import was not rejected' }
    if ((Get-FileHash -LiteralPath $imported -Algorithm SHA256).Hash -ne $hash) { throw 'valid cache changed after failed import' }
    if (Get-ChildItem -LiteralPath $cache -Filter '*.import-*' -Force) { throw 'temporary import file survived' }
    $rejected = $false
    try { Install-VerifiedTorCache -Archive $archive -Destination $cache -ExpectedSha256 $hash } catch { $rejected = $_.Exception.Message -like '*SHA-256 mismatch*' }
    if (-not $rejected) { throw 'tampered archive was not rejected' }
    Write-Host 'PASS: verified local import, corrupt cache replaced, invalid import rejected without modifying valid cache; cached binary refreshed, stale DLL removed, user state preserved, tampered archive rejected; no Tor process started.'
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
