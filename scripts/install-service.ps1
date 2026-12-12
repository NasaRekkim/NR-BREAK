$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force -Path (Join-Path $Root "logs") | Out-Null
$Conf = Join-Path $Root "winws2.conf"
$Exe = Join-Path $Root "bin\win\winws2.exe"

if (-not (Test-Path $Exe)) {
    throw "winws2.exe not found at $Exe"
}

$ArgsList = @(
    "--hostlist-auto-debug=$Root\logs/hostlist-auto.log",
    "--wf-tcp-out=80,443,2053,2083,2087,2096,8443",
    "--wf-tcp-in=80,443,2053,2083,2087,2096,8443",
    "--wf-udp-out=443,19294-19344,50000-65535",
    "--wf-udp-in=443,19294-19344,50000-65535",
    "--lua-init=@$Root\lua/zapret-lib.lua",
    "--lua-init=@$Root\lua/zapret-antidpi.lua",
    "--lua-init=@$Root\lua/zapret-auto.lua",
    "--lua-init=@$Root\lua/custom-dpi.lua",
    "--blob=fake_tls_google:@$Root\files/fake/tls_clienthello_www_google_com.bin",
    "--blob=fake_tls_sber:@$Root\files/fake/tls_clienthello_sberbank_ru.bin",
    "--blob=fake_quic_google:@$Root\files/fake/quic_initial_www_google_com.bin",
    "--blob=fake_discord_udp:@$Root\files/fake/discord-ip-discovery-with-port.bin",
    "--filter-udp=443",
    "--hostlist=$Root\lists/domains-google.txt",
    "--hostlist=$Root\lists/domains-bypass.txt",
    "--hostlist=$Root\lists/domains-games.txt",
    "--hostlist-exclude=$Root\lists/domains-exclude.txt",
    "--out-range=-n8",
    "--in-range=-n4",
    "--lua-desync=circular:fails=2:udp_out=4:udp_in=1",
    "--in-range=x",
    "--payload=quic_initial",
    "--lua-desync=fake:blob=fake_quic_google:ip_autottl=-2,3-20:ip_ttl=5:repeats=6:strategy=1",
    "--lua-desync=send:ipfrag=ipfrag2:ipfrag_pos_udp=8:ipfrag_disorder:strategy=2",
    "--lua-desync=drop:strategy=2",
    "--new",
    "--filter-udp=50000-65535",
    "--filter-l7=discord,stun",
    "--out-range=-n8",
    "--in-range=-n4",
    "--lua-desync=circular:fails=2:udp_out=4:udp_in=1",
    "--in-range=x",
    "--lua-desync=fake:blob=fake_discord_udp:ip_autottl=-2,3-20:ip_ttl=6:repeats=6:strategy=1",
    "--lua-desync=fake:blob=fake_discord_udp:ip_autottl=-2,3-20:ip_ttl=7:repeats=6:strategy=2",
    "--lua-desync=send:ipfrag=ipfrag2:ipfrag_pos_udp=8:ipfrag_disorder:strategy=3",
    "--lua-desync=drop:strategy=3",
    "--new",
    "--filter-udp=19294-19344",
    "--out-range=-n12",
    "--in-range=-n4",
    "--lua-desync=circular:fails=2:udp_out=4:udp_in=1",
    "--in-range=x",
    "--lua-desync=fake:blob=fake_quic_google:ip_autottl=-2,3-20:ip_ttl=6:repeats=6:strategy=1",
    "--lua-desync=fake:blob=fake_discord_udp:ip_autottl=-2,3-20:ip_ttl=7:repeats=6:strategy=2",
    "--lua-desync=send:ipfrag=ipfrag2:ipfrag_pos_udp=8:ipfrag_disorder:strategy=3",
    "--lua-desync=drop:strategy=3",
    "--new",
    "--filter-tcp=443",
    "--hostlist=$Root\lists/domains-google.txt",
    "--out-range=-s34228",
    "--in-range=-s5556",
    "--lua-desync=circular:fails=3:retrans=3:nld=2:time=60",
    "--in-range=x",
    "--payload=tls_client_hello",
    "--lua-desync=fake:blob=fake_tls_google:tls_mod=rnd,dupsid:tcp_seq=-10000:ip_id=zero:repeats=8:strategy=1",
    "--lua-desync=multidisorder:pos=1,midsld:ip_id=zero:strategy=1",
    "--lua-desync=fakeddisorder:pos=midsld:tcp_seq=-10000:ip_id=zero:strategy=2",
    "--lua-desync=tls_client_hello_clone:blob=fake_cloned:sni_del:sni_first=www.google.com:fallback=fake_tls_google:strategy=3",
    "--lua-desync=fake:blob=fake_cloned:ip_autottl=-2,3-20:ip_ttl=5:repeats=4:strategy=3",
    "--lua-desync=multisplit:pos=1,midsld:strategy=3",
    "--lua-desync=fakeddisorder:pos=2:seqovl=1:badsum:tcp_md5:strategy=4",
    "--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:strategy=5",
    "--new",
    "--filter-tcp=80,443,2053,2083,2087,2096,8443",
    "--hostlist=$Root\lists/domains-bypass.txt",
    "--hostlist=$Root\lists/domains-games.txt",
    "--hostlist-auto=$Root\lists/domains-auto.txt",
    "--hostlist-auto-fail-threshold=2",
    "--hostlist-auto-retrans-threshold=2",
    "--hostlist-exclude=$Root\lists/domains-exclude.txt",
    "--out-range=-s34228",
    "--in-range=-s5556",
    "--lua-desync=circular:fails=3:retrans=3:nld=2:time=60",
    "--in-range=x",
    "--payload=tls_client_hello",
    "--lua-desync=fake:blob=fake_tls_google:tls_mod=rnd,dupsid:tcp_seq=-10000:ip_id=zero:repeats=8:strategy=1",
    "--lua-desync=multidisorder:pos=1,midsld:ip_id=zero:strategy=1",
    "--lua-desync=tls_client_hello_clone:blob=fake_cloned:sni_del:sni_first=www.google.com:fallback=fake_tls_google:strategy=2",
    "--lua-desync=fake:blob=fake_cloned:ip_autottl=-2,3-20:ip_ttl=5:repeats=4:strategy=2",
    "--lua-desync=multisplit:pos=1,midsld:strategy=2",
    "--lua-desync=fakeddisorder:pos=2:seqovl=1:badsum:tcp_md5:strategy=3",
    "--lua-desync=fake:blob=fake_tls_google:tls_mod=rnd,rndsni,dupsid:fool=custom_fool_randseq:repeats=6:strategy=4",
    "--lua-desync=multisplit:pos=2:seqovl=652:strategy=4",
    "--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:strategy=5",
    "--lua-desync=fake:blob=fake_tls_sber:badsum:repeats=6:strategy=6",
    "--lua-desync=multisplit:pos=1,midsld:strategy=6",
    "--payload=http_req",
    "--lua-desync=multisplit:pos=method+2:strategy=1",
    "--lua-desync=fakeddisorder:pos=host:badsum:strategy=2",
    "--lua-desync=multisplit:pos=host:strategy=3",
    "--lua-desync=multidisorder:pos=host:strategy=4",
    "--lua-desync=hostfakesplit:host=www.google.com:strategy=5",
    "--lua-desync=http_methodeol:strategy=6"
)

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllLines($Conf, $ArgsList, $Utf8NoBom)

$Conflicts = @("zapret", "GoodByeDPI", "ByeDPI", "AmneziaVPN-service", "AmneziaVPNSplitTunnel", "HappService")
foreach ($svc in $Conflicts) {
    & sc.exe stop $svc 2>&1 | Out-Null
}
& sc.exe stop "win-dpi-bypass" 2>&1 | Out-Null
Get-Process winws, winws2, goodbyedpi -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

for ($i = 0; $i -lt 10; $i++) {
    if (-not (Get-Process winws, winws2 -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 300
}

& sc.exe stop "WinDivert" 2>&1 | Out-Null
Start-Sleep -Milliseconds 800

$BinPath = "`"$Exe`" @`"$Conf`""
$ExistingSvc = & sc.exe query "win-dpi-bypass" 2>&1
if ($LASTEXITCODE -eq 0) {
    & sc.exe config "win-dpi-bypass" binPath= $BinPath DisplayName= "NR-BREAK DPI Bypass" start= auto | Out-Null
} else {
    & sc.exe create "win-dpi-bypass" binPath= $BinPath DisplayName= "NR-BREAK DPI Bypass" start= auto | Out-Null
}
& sc.exe failure "win-dpi-bypass" reset= 60 actions= restart/5000/restart/5000/restart/5000 | Out-Null
& sc.exe start "win-dpi-bypass" | Out-Null

$Started = $false
for ($i = 0; $i -lt 10; $i++) {
    Start-Sleep -Milliseconds 500
    $q = (& sc.exe query "win-dpi-bypass" 2>&1) -join "`n"
    if ($q -match "RUNNING") {
        $Started = $true
        break
    }
}

& sc.exe query "win-dpi-bypass"
if (-not $Started) {
    Write-Error "Failed to start win-dpi-bypass service."
    exit 1
}
