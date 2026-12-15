# Security Policy

## Reporting a Vulnerability

If you discover a security issue in NR-BREAK (for example, service privilege escalation, command injection, or binary tampering), please report it privately via GitHub Security Advisories or open a minimal issue without exploit details asking for a private contact.

## Scope & Verification

- Release binaries (`NR-BREAK.exe`, `NR-BREAK_*_x64-setup.exe`) are built automatically in GitHub Actions and published with `SHA256SUMS.txt` and build provenance attestations.
- `scripts/gateway.ps1` verifies the SHA256 hash of `tor-expert-bundle-windows-x86_64-16.0.4.tar.gz` before extraction.
- The Windows service `win-dpi-bypass` runs as `LocalSystem` and enforces strict directory ACLs (`SYSTEM` and `Administrators` full control, `Users` read/execute only).
