# Maintainer-reported hardware acceptance — 2027-01-02

Candidate: PR #10, head `7c7742a17265c735adc8ac02b12e7c2cea19b680`, [staged Release run 53285206721](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53285206721), [verified assets](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53285206721/artifacts/18459733979). The maintainer supplied a separate validation report; the following is a sanitized summary of reported results. These observations refer to that candidate only, not subsequent code or an untested stable release.

| Platform / gate | Reported result |
|---|---|
| Workstation: all seven checksums and three distribution asset attestations | PASS |
| Windows 11 x64 bare metal: upgrade from v2.0.0, three user lists retained | PASS |
| Windows: service start and basic HTTPS/TLS reachability | PASS (two initial HTTP benchmark targets timed out; no universal compatibility claim) |
| Windows: stop and ownership/WinDivert cleanup | **FAIL** — short 8.3 path misclassified as foreign, driver remained running, resource reporting incorrectly zero |
| Windows: isolated tamper rejection, portable upgrade, injected-failure rollback | PASS |
| Windows: uninstall, clean install, UI launch and unrelated DNS/Defender/VPN settings retained | PASS |
| Windows: offline Tor cache fixture | PASS |
| Windows: live Tor cold start | NOT TESTED |
| Keenetic Hero 4G+ (KN-2311), KeeneticOS 5.2.3, mipsel: correct/wrong digest verify-only | PASS |
| Keenetic mipsel: install, canonical process identity, start/stop, IPv4 baseline, sentinel upgrade, rollback and uninstall | PASS |
| Keenetic mipsel: reboot persistence | NOT TESTED (avoided interruption to home network) |
| Keenetic arm64: hardware lifecycle and rollback | NOT TESTED |

The report identified a path-comparison regression affecting 8.3 and runtime junction paths. The subsequent fix must be retested with the newly built and attested assets: service stop, remaining own process count, shared driver handling, diagnostics and resource reporting. Do not unload a shared WinDivert driver still in use by another application. No claims are made about IPv6, arm64, reboot persistence, or live Tor startup.

The maintainer also reported additional local changes not included in the tested commit. They require a separate diff and review before any integration; this document does not imply they have been applied. Do not publish a stable release solely on the basis of this report.

## Round 2 — Windows bare-metal retest

Candidate `300f19bb141f8d45245e5d08a164ecb3f63029a5`, [staged artifact](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53293149328/artifacts/18463509460). Source: maintainer-supplied Round 2 report, sanitized. All seven hashes and three distribution attestations reported PASS. Actual NTFS short-path/junction recognition, active-service upgrade preserving three lists, managed StopDpi and WinDivert unload, resource reporting (13.29 MB working set, 0.05 CPU seconds), diagnostics and invariance of unrelated settings reported PASS. Eight of ten HTTPS targets passed the one-round check; X and Catbox timed out. Live Tor cold start reported FAIL: Schannel revocation endpoint offline and network resets; existing data preserved, local port closed, no remaining Tor process, DPI unaffected. Keenetic reboot and arm64 remain untested.

## Round 3 — automated candidate evidence

Candidate `0cf8e1e2c2cea33327fa6c9ef2cb58b318004840`, [release artifact](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53297635137/artifacts/18466266096). All four workflows passed. Independently downloaded artifact ZIP matched GitHub's SHA-256 `2d54f420a0e9d0be6ad30fe66a987a6a5a4688fd98e2380a29d84db3e80b0b98`; all seven internal files matched SHA256SUMS.txt. The source-digest-bound attestation verification and negative test passed in the hosted Release job. Dist package digests:

| Package | SHA-256 |
|---|---|
| Windows setup | ef32ae90457ab326bad6260bf60ce775eccaeade85283b5f5075025ed728379a |
| Windows portable | 37861cc5c50a8e5320549ea492e64b55bb9494080ac66b6f0f66a6f0e25f95c8 |
| Keenetic | f3baeae477f802417ba2c15473f0705e5f0f656ced6169d13b6bdec0b0f8d6bc |

Source code fixes include verified local Tor archive import, active VPN conflict checks and updated shared profile; the previous hardware tests do not establish live behavior of this candidate. Linux local updater fixtures and Windows hosted upgrade/rollback passed. Stable publication remains blocked pending hardware and redistribution scope review.
