# Roadmap

The items below are planned acceptance criteria, not claims about shipped releases.

## Next stable release
- [ ] Review the installer, proxy helper and regression tests in a pull request.
- [ ] Validate Windows clean install, upgrade, failure recovery and uninstall on clean VMs.
- [ ] Validate Keenetic on supported hardware.
- [ ] Verify release attestations on the client before executing updates; document a trustworthy offline verification path.
- [ ] Separate the UI from privileged service operations with narrowly authorized IPC.
- [ ] Verify exact upstream sources and redistribution obligations for every bundled component; ship license texts and a versioned SBOM with every release.
- [ ] Run dependency audits and triage advisories.
- [ ] Publish reproducible, anonymized benchmark results and real user feedback.

## Ongoing maintenance
- Review dependency and security updates.
- Preserve backwards compatibility or document breaking changes.
- Maintain English and Russian documentation and publicly track reproducible issues.
- Record download counts accurately; do not equate asset downloads with unique users.
