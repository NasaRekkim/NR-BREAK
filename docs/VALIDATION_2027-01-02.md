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
