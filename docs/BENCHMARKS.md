# NR-BREAK Field Benchmark Methodology

Automated HTTP status codes do **not** prove that video streaming, WebRTC voice calls, or game backend authentication work reliably. This document defines how to compare `NR-BREAK v2.0.0`, `NR-BREAK v1.4.0`, and `Flowseal` on identical hardware and ISP conditions.

## Rules for Fair Comparison
1. Record date, ISP/region, Windows build (or Keenetic model/OS), exact software version/commit, and DNS mode (DoH/plain).
2. Run only **one** DPI bypass / VPN at a time (verify `sc query WinDivert` and `Get-Process winws,winws2` between runs).
3. Never include personal tokens, real external IPs, or private domains (`user-exclude.txt`) in published reports.

## Layer 1 — Automated HTTP/TLS & Resource Check
Run from the installation folder:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\benchmark.ps1 -Rounds 3 -Label v2.0.0
```
Collects:
- `winws2.exe` memory (`WorkingSet64`, MB) and cumulative CPU time
- 3-round HTTP/TLS success rate and average latency across 10 targets
- Optional Tor gateway (`127.0.0.1:9050`) reachability to `api.telegram.org`

Outputs anonymized `.json` and `.md` reports in `logs/`.

## Layer 2 — Manual Real-Workload Checklist (20-Minute Session)
Record pass/fail and observations for each item:
- **YouTube:** 1080p60 / 4K video start time and zero mid-stream stalls over 5+ minutes.
- **Discord Voice:** Join voice channel, verify WebRTC connection < 3 s, monitor ping stability (no 5000 ms spikes) over 20 minutes.
- **Hunt: Showdown (CryCloud):** Steam auth + Easy Anti-Cheat + CryCloud `SigningIn` (no `0x30001` error) + match ping stability.
- **Upgrade & Rollback:** Upgrade `v1.3.4 → v2.0.0` via NSIS and `update.ps1`; confirm `lists/user-exclude.txt` and `lists/user-bypass.txt` survive intact.
- **Tor Gateway (optional):** Enable `127.0.0.1:9050`, record bootstrap time to 100%, verify Telegram connection.
