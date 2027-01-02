# NR-BREAK

[Русская документация](README.md) · [Architecture](docs/ARCHITECTURE.md) · [Security](SECURITY.md)

NR-BREAK is an independently maintained, open-source control and diagnostics application for Windows and Keenetic routers. It integrates the upstream [zapret2](https://github.com/bol-van/zapret2) packet engine rather than claiming to replace or originate it.

## Scope

- A Rust/Tauri desktop control layer for Windows x64, with a service lifecycle manager and local diagnostics.
- Shell-based lifecycle management on supported Keenetic Entware targets (arm64 and mipsel; IPv4 only).
- Versioned profiles, release checks, integrity verification and backup/rollback workflows.
- Optional networking integrations. The Tor gateway retains the pinned verified archive and refreshes its executable directory on each cold start; the external IP test is explicitly user-initiated. Automatic download is restricted to official Tor servers with normal TLS validation. If unavailable, obtain the pinned official archive on a trusted connection, stop the gateway, and from the installation directory run `powershell -NoProfile -File .\scripts\gateway.ps1 -PrepareOnly -LocalBundle 'C:\path\tor-expert-bundle-windows-x86_64-16.0.4.tar.gz'`. The import checks the pinned SHA-256 before replacing the cache and does not launch Tor. The Spotify helper requires a trusted user-supplied proxy; public proxy discovery is not supported.

## Installation and trust

Use the [official releases](https://github.com/NasaRekkim/NR-BREAK/releases) and read the Russian installation documentation. The automatic Windows installer/updater requires the official GitHub CLI (`gh`) authenticated to GitHub; it stops if release provenance cannot be verified. Review `SHA256SUMS.txt` and GitHub build provenance before running binaries. A checksum alone does not establish authenticity. Do not disable antivirus protection. DNS changes in the revised bootstrap are opt-in.

The application currently needs elevated privileges on Windows. Desktop privilege separation and on-router automatic provenance verification remain planned. Keenetic updates require an independently verified local archive and trusted SHA-256; see [release validation](docs/RELEASE_VALIDATION.md). See [SECURITY.md](SECURITY.md).

## Development

For Windows x64, install the Rust stable toolchain, Node.js, the Tauri Windows build prerequisites and PowerShell. From the repository root:

```sh
cd app
npm ci
npm run tauri -- build --bundles nsis
```

See [CONTRIBUTING.md](CONTRIBUTING.md) and [the CI workflow](.github/workflows/ci.yml) for checks. A successful build is not proof of compatibility on all networks or devices.

## Attribution and licensing

The NR-BREAK-owned code is MIT-licensed. Bundled libraries and upstream components retain their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). NR-BREAK is not affiliated with Spotify, Telegram, Discord, YouTube or other third-party services.

## Maintenance

See the [roadmap](ROADMAP.md), [privacy notes](PRIVACY.md), and [changelog](CHANGELOG.md). Report bugs with reproducible details and sanitized diagnostics. Report security issues privately.
