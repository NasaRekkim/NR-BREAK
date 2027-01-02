# Roadmap

The items below are planned acceptance criteria, not claims about shipped releases.

## Next stable release
- [ ] Review the installer, proxy helper and regression tests in a pull request.
- [x] Automate Windows clean install, upgrade from v2.0.0, injected failure recovery and uninstall on hosted Windows VMs.
- [x] Reproduce and document an 8.3 path ownership defect during maintainer-reported bare-metal Windows acceptance; upgrade, network checks, uninstall and rollback passed for the tested candidate.
- [x] Maintainer-reported managed service stop, WinDivert cleanup and resource reporting passed on bare-metal Windows candidate 300f19b.
- [x] Maintainer-reported verified local Tor archive import, tamper rejection, live bootstrap to 100%, SOCKS port and clean stop passed on candidate c5bf9c6.
- [ ] Online cold download still fails under the tested ISP with normal TLS; retain strict TLS and document the verified offline import requirement on affected networks.
- [ ] Retest shared Amnezia conflict classification and bounded stop on revised candidate; active VPN must be disconnected manually.
- [ ] Validate actual game session (CryCloud TCP 61088); synthetic HTTPS probes are not live gameplay.
- [x] Maintainer-reported Keenetic mipsel install, service lifecycle, IPv4 baseline, upgrade, controlled rollback and uninstall passed on candidate 7c7742a.
- [ ] Validate Keenetic mipsel reboot persistence and arm64 hardware.
- [x] Add mandatory provenance verification for remote Windows bootstrap and updates; staged release attestation and tamper rejection tested.
- [x] Implement independently verified local-archive Keenetic update path and non-mutating verification mode.
- [x] Maintainer-reported local package verification on actual Keenetic mipsel passed with correct/wrong digest; on-router automatic provenance verification remains planned.
- [ ] Separate the UI from privileged service operations with narrowly authorized IPC.
- [x] Add upstream license notices and a generated lockfile/bundled-binary SBOM to packaging.
- [x] Verify exact Cygwin source and WinDivert source archives and stage them for release.
- [ ] Complete remaining redistribution obligations and transitive license review.
- [x] Run dependency audits and triage the initial vulnerability findings.
- [ ] Monitor informational dependency maintenance notices and repeat vulnerability audits.
- [x] Review the generated dependency-license and public repository-metrics evidence; retain exact Rust notices and source archives for flagged packages.
- [ ] Confirm scope of supplemental notices and resolve historical Tor mirror/source obligations.
- [ ] Publish reproducible, anonymized benchmark results and real user feedback.

## Ongoing maintenance
- Review dependency and security updates.
- Preserve backwards compatibility or document breaking changes.
- Maintain English and Russian documentation and publicly track reproducible issues.
- Record download counts accurately; do not equate asset downloads with unique users.
