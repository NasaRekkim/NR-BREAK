# Roadmap

The items below are planned acceptance criteria, not claims about shipped releases.

## Next stable release
- [ ] Review the installer, proxy helper and regression tests in a pull request.
- [x] Automate Windows clean install, upgrade from v2.0.0, injected failure recovery and uninstall on hosted Windows VMs.
- [ ] Validate actual WinDivert service and network behavior on representative Windows hardware/VM.
- [ ] Validate Keenetic on supported hardware.
- [x] Add mandatory provenance verification for remote Windows bootstrap and updates; staged release attestation and tamper rejection tested.
- [ ] Provide automated provenance verification on Keenetic and validate the offline verification path.
- [ ] Separate the UI from privileged service operations with narrowly authorized IPC.
- [x] Add upstream license notices and a generated lockfile/bundled-binary SBOM to packaging.
- [x] Verify exact Cygwin source and WinDivert source archives and stage them for release.
- [ ] Complete remaining redistribution obligations and transitive license review.
- [x] Run dependency audits and triage the initial vulnerability findings.
- [ ] Monitor informational dependency maintenance notices and repeat vulnerability audits.
- [ ] Review the generated dependency-license and public repository-metrics evidence.
- [ ] Publish reproducible, anonymized benchmark results and real user feedback.

## Ongoing maintenance
- Review dependency and security updates.
- Preserve backwards compatibility or document breaking changes.
- Maintain English and Russian documentation and publicly track reproducible issues.
- Record download counts accurately; do not equate asset downloads with unique users.
