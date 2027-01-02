# Release validation / Проверка релиза

A release remains a candidate until all applicable gates pass. Do not disable Defender/SmartScreen, anti-cheat, router security, or existing safety controls. Test on a disposable Windows x64 VM or a spare machine and a spare Keenetic router with local recovery access. Do not test remote-only production networking equipment.

## Verify the package on a trusted workstation

Install and authenticate the official GitHub CLI. Download the exact asset from the versioned release (for PR artifacts use the exact cited workflow run, not the latest release). For a stable v2.1.0 release, for example:

```sh
gh attestation verify NR-BREAK-v2.1.0-keenetic.tar.gz --repo NasaRekkim/NR-BREAK --signer-workflow NasaRekkim/NR-BREAK/.github/workflows/release.yml --source-ref refs/tags/v2.1.0 --deny-self-hosted-runners
shasum -a 256 NR-BREAK-v2.1.0-keenetic.tar.gz
```

For a PR candidate use the originating workflow's source ref (normally refs/pull/10/merge) and exact source digest shown in the verified attestation; do not substitute a release tag that does not exist. Stop if verification fails. Transfer the unchanged archive and obtain the SHA-256 separately from the verified workstation. On Keenetic, use the update script from the verified candidate to preflight without mutation:

```sh
sh /path/to/verified-candidate/keenetic/update.sh --local /opt/tmp/NR-BREAK-v2.1.0-keenetic.tar.gz --sha256 YOUR_VERIFIED_SHA256 --verify-only
```

Replace the placeholder with the actual digest. The router checks the digest and package structure; it does not independently verify the GitHub signature. Once the hardware is backed up and you have local recovery access, remove --verify-only to test the update. Existing v2.0.0 router updaters do not implement these flags; use the verified candidate script for the first transition.

## Windows x64 manual acceptance

- Record CPU architecture, Windows build, exact artifact digest, and whether hardware/VM; keep a recovery snapshot.
- Verify the installer and portable artifact using the same workflow identity. Keep other networking software unchanged; do not force-stop third-party processes.
- Confirm clean install, UI launch and three user lists retained on v2.0.0 upgrade. Record actual service status before start, after start and after stop; verify basic local/network functionality and check rollback on an isolated test installation.
- Confirm uninstall does not leave the NR-BREAK service or change unrelated settings. Verify Defender/DNS settings are unchanged unless explicitly opted in.
- Optional Tor: a cold start must restore from the pinned archive, preserve state, and report bootstrap status. If the official download fails TLS validation, do not disable certificate or revocation checking. Obtain the official pinned archive through a trusted connection, stop the gateway and run `powershell -NoProfile -File .\scripts\gateway.ps1 -PrepareOnly -LocalBundle 'C:\path\tor-expert-bundle-windows-x86_64-16.0.4.tar.gz'` from the installation directory. Test the subsequent live cold start separately. Do not intentionally corrupt a live production cache; use the offline fixture test instead.

## Keenetic arm64 and mipsel manual acceptance (separately)

- Record model, firmware, Entware architecture and exact candidate digest; back up router settings and Entware state, and ensure physical or local recovery access.
- Perform --verify-only using a verified archive. Check that an intentionally wrong digest is rejected before any changes.
- On a spare router, test install, service start/stop/status, baseline connectivity, reboot, upgrade with sentinel user lists and restoration after a controlled failure. Verify IPv4 only; do not infer IPv6 support.
- Confirm stop/uninstall removes only NR-BREAK rules and process, and unrelated connectivity remains normal. Stop immediately and restore from backup if unexpected behavior occurs.

## Report template

Record each item as PASS / FAIL / NOT TESTED, with date, architecture, firmware/build, artifact digest and short observations. Do not publish IP addresses, tokens, private domains, device serial numbers or unreviewed full logs. Hosted CI and synthetic verification tests are not substitutes for these hardware gates.

For maintainers using a local assistant (Gemini, Codex or another tool), ask it to perform only the above explicit tests on an isolated machine, record actual outcomes, and stop on prompts or blockers. Do not give it passwords, recovery keys or GitHub tokens through chat.
