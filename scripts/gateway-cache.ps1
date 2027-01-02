# Import a local, pinned official archive without relaxing TLS validation.
# The caller holds the cache preparation lock. Verify the staged bytes before promotion.
function Import-NrVerifiedTorBundle {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Archive,
        [Parameter(Mandatory=$true)][string]$ExpectedSha256
    )
    $ErrorActionPreference = 'Stop'
    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) {
        throw 'Local Tor bundle is not a file.'
    }
    $stage = $Archive + '.import-' + [guid]::NewGuid().ToString('N')
    try {
        Copy-Item -LiteralPath $Source -Destination $stage
        if ((Get-FileHash -LiteralPath $stage -Algorithm SHA256).Hash -ne $ExpectedSha256) {
            throw 'Local Tor bundle SHA-256 mismatch; cache unchanged.'
        }
        if (Test-Path -LiteralPath $Archive) {
            if ((Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -eq $ExpectedSha256) {
                return
            }
            # Same-directory replacement; never promote an unverified archive.
            [IO.File]::Replace($stage, $Archive, ($stage + '.previous'))
        } else {
            [IO.File]::Move($stage, $Archive)
        }
    } finally {
        Remove-Item -LiteralPath $stage, ($stage + '.previous') -Force -ErrorAction SilentlyContinue
    }
}

# Recreate executable files from the pinned archive before every cold start.
function Install-VerifiedTorCache {
    param(
        [Parameter(Mandatory=$true)][string]$Archive,
        [Parameter(Mandatory=$true)][string]$Destination,
        [Parameter(Mandatory=$true)][string]$ExpectedSha256
    )
    $ErrorActionPreference = 'Stop'
    if ((Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -ne $ExpectedSha256) {
        throw 'Tor bundle SHA-256 mismatch; refusing to extract or start.'
    }
    $stage = Join-Path $Destination ('.stage-' + [guid]::NewGuid().ToString('N'))
    $oldTor = Join-Path $stage 'previous-tor'
    $oldDocs = Join-Path $stage 'previous-docs'
    $tor = Join-Path $Destination 'tor'
    $docs = Join-Path $Destination 'docs'
    New-Item -ItemType Directory -Path $stage | Out-Null
    $completed = $false
    try {
        & tar.exe -xzf $Archive -C $stage
        if ($LASTEXITCODE -ne 0) { throw 'Tor bundle extraction failed.' }
        $newTor = Join-Path $stage 'tor'
        $newDocs = Join-Path $stage 'docs'
        foreach ($rel in @('tor/tor.exe','tor/pluggable_transports/lyrebird.exe','data/geoip','data/geoip6','data/torrc-defaults','docs/tor.txt')) {
            if (-not (Test-Path -LiteralPath (Join-Path $stage $rel) -PathType Leaf)) { throw "Missing bundle file: $rel" }
        }
        # The binary directory is replaced as a whole; stale executables/DLLs cannot survive.
        # The state directory is retained; only exact upstream static data files are refreshed.
        $data = Join-Path $Destination 'data'
        New-Item -ItemType Directory -Force -Path $data | Out-Null
        foreach ($leaf in @('geoip','geoip6','torrc-defaults')) {
            Copy-Item -LiteralPath (Join-Path $stage "data/$leaf") -Destination (Join-Path $data $leaf) -Force
        }
        if (Test-Path -LiteralPath $tor) { Move-Item -LiteralPath $tor -Destination $oldTor }
        if (Test-Path -LiteralPath $docs) { Move-Item -LiteralPath $docs -Destination $oldDocs }
        Move-Item -LiteralPath $newTor -Destination $tor
        Move-Item -LiteralPath $newDocs -Destination $docs
        $completed = $true
    } catch {
        # No process is started on error. Keep previous files only for recovery, never as a bypass.
        if ((Test-Path -LiteralPath $oldTor) -and -not (Test-Path -LiteralPath $tor)) {
            Move-Item -LiteralPath $oldTor -Destination $tor -ErrorAction SilentlyContinue
        }
        if ((Test-Path -LiteralPath $oldDocs) -and -not (Test-Path -LiteralPath $docs)) {
            Move-Item -LiteralPath $oldDocs -Destination $docs -ErrorAction SilentlyContinue
        }
        throw
    } finally {
        if ($completed -or (-not (Test-Path -LiteralPath $oldTor) -and -not (Test-Path -LiteralPath $oldDocs))) {
            Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
        } else {
            Write-Warning "Gateway recovery files retained at $stage"
        }
    }
}
