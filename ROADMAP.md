# Roadmap

The items below are planned acceptance criteria, not claims about shipped releases.

## Next stable release
- [ ] Review the installer, proxy helper and regression tests in a pull request.
- [ ] Validate Windows clean install, upgrade, failure recovery and uninstall on clean VMs.
- [ ] Validate Keenetic on supported hardware.
- [x] Add mandatory provenance verification for remote Windows bootstrap and updates (integration verification pending).
- [ ] Provide automated provenance verification on Keenetic and validate the offline verification path.
- [ ] Separate the UI from privileged service operations with narrowly authorized IPC.
- [x] Add upstream license notices and a generated lockfile/bundled-binary SBOM to packaging.
- [ ] Verify exact Cygwin source package and all redistribution obligations before stable publication.
- [ ] Run dependency audits and triage advisories.
- [ ] Publish reproducible, anonymized benchmark results and real user feedback.

## Ongoing maintenance
- Review dependency and security updates.
- Preserve backwards compatibility or document breaking changes.
- Maintain English and Russian documentation and publicly track reproducible issues.
- Record download counts accurately; do not equate asset downloads with unique users.
