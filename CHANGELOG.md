# Changelog

## v2.1.0 (unreleased)

- Share conflict classification between GUI and installer; ignore idle Amnezia driver/daemon, require manual active VPN disconnect, never automatically stop kernel drivers, and use non-waiting service stop with a bounded 10-second status wait. Refuse reinstall/dry-run while own engine is active.

- Verify all nine native WebView2 SDK files against Microsoft's versioned NuGet package and include the exact SDK notice and origin evidence with the distribution and source archives.

- Include the pinned full MPL-2.0 license text for selectors 0.41.0 with its retained original archive; distinguish canonical text from upstream notices and record exact artifact validation evidence.

- Integrate maintainer local profile and game-domain changes for Hunt CryCloud TCP 61088; live gameplay retest pending.
- Ignore the idle Amnezia daemon in conflict detection; distinguish active tunnel services/adapters and require explicit consent before stopping running services. DoH configuration remains opt-in and updates existing entries with error reporting.
- Add Crytek HTTP reachability to the benchmark and normalize updater paths before user-file preservation checks; exercise local updater fixtures on Windows and Linux.

- Add a hash-verified offline Tor bundle import path and include `lencr.org` in the managed domain list to address reported certificate revocation endpoint resets; retain normal TLS validation.

- Require a trusted user-supplied Spotify proxy; remove public proxy discovery.
- Stop creating antivirus exclusions and make bootstrap DNS changes opt-in.
- Add isolated proxy tests, dependency audit workflow and English maintenance documentation.
- Document outstanding trust, privacy and privilege-separation work.
- Require GitHub provenance for remote Windows updates and installation.
- Bundle upstream license notices and generate a versioned SPDX dependency inventory.
- Add Windows installer build and upload to PR CI; scope release job permissions.
- Update zbus and zvariant to address four RustSec advisories.
- Include checksum-verified upstream Rust notices in Windows packages and original source archives for flagged license expressions alongside releases.
- Revalidate the retained Tor archive and replace stale cached binaries on each cold start; no automatic external-IP lookup on startup.
- Collect official Tor component documents for redistribution review and add offline cache regression tests; stop automatic use of the legacy third-party mirror.
- Require independently verified local Keenetic update archives with explicit trusted digests, add non-mutating verification, and preserve init/hook backup for rollback.
- Do not guess missing WAN interfaces; check process identity before stopping it and require successful firewall setup.
- Fix Windows 8.3/junction process ownership with normalized final paths, strict directory boundaries and conservative shared WinDivert cleanup. Add regression tests and propagate service-stop failures.

All notable changes to **NR-BREAK** are documented in this file.

## [2.0.0] - 2026-12-25

### Pluggable Control Platform
- Extracted reusable Rust control library (`app/src-tauri/src/lib.rs` -> `nr_break`) with a pluggable `EngineAdapter` trait, `Zapret2Adapter` (`zapret2 v1.0.9`), and `EngineController` decoupled from Tauri IPC and UI.
- Added `manifest.rs` for `SHA256SUMS.txt` parsing and cryptographic digest verification, plus profile validation (`validate_profile_args`) and engine lifecycle tests via `MockAdapter`.
- Clearly separated **Stable** core bypass, **Optional** Tor+Snowflake gateway, and **Experimental** Spotify SOCKS5 helper in the UI (`app/ui/index.html`) and exposed engine metadata (`zapret2 1.0.9`).
- Added in-app privacy-aware log collection (`Сбор логов` with confirmation dialog, Discord logs excluded by default) and labeled quick test explicitly as `HTTP-тест`.
- Added reproducible field benchmark script (`scripts/benchmark.ps1`), architecture specification (`docs/ARCHITECTURE.md`), and benchmark methodology (`docs/BENCHMARKS.md`).

## [1.5.0] - 2026-12-25

### Modular Architecture
- Decomposed monolithic `app/src-tauri/src/main.rs` (700+ lines) into independent domain modules: `state.rs`, `config.rs`, `service.rs`, `gateway.rs`, `spotify.rs`, `diagnostics.rs`, and `updater.rs`.
- Eliminated Tor configuration duplication between Rust and PowerShell via shared `config/torrc.template`.
- Replaced locale-dependent `sc.exe` output parsing in Rust with invariant .NET `Get-Service` enum queries (`Running` / `StartPending` / `StopPending` / `Stopped` and `Automatic` / `Manual`).
- Added explicit 5-state UI model (`stopped`, `starting`, `running`, `error`, `recovering`) and visually separated optional add-on modules (`Tor + Snowflake`, `Spotify SOCKS5`) from core DPI bypass.
- Added `unminimize()` before `show()`/`set_focus()` on tray click and single-instance wakeups.
- Added unit tests across `state`, `config`, `spotify`, and `diagnostics`.

## [1.4.0] - 2026-12-25

### Core & Dependencies
- Updated bundled `zapret2` (`winws2.exe`, `nfqws2` for `linux-arm64` and `linux-mipsel`, and all 6 upstream `lua/zapret-*.lua` libraries) as a coherent set from `v1.0.7` to `v1.0.9` (`7ed89108`), verified against upstream `sha256sum.txt`.
- Documented exact upstream tag, commit SHA, and SHA-256 digests for all bundled Windows and Linux binaries in `THIRD_PARTY_NOTICES.md`, enforced automatically in CI.
- Added `app/package-lock.json` and `app/src-tauri/Cargo.lock` for reproducible builds (`npm ci`, `cargo --locked`).

### Verified Updaters & Rollback
- Rewrote `scripts/update.ps1`: downloads portable `.zip` + `SHA256SUMS.txt`, validates SHA-256 and archive integrity in a staging directory **before** stopping `win-dpi-bypass`, normalizes semver (`v1.4.0` vs `1.4.0`), refuses downgrades/same-version loops without `-Force`, backs up modified files, validates with `winws2 --dry-run`, and automatically rolls back on any failure.
- Rewrote `keenetic/update.sh`: downloads the dedicated `NR-BREAK-*-keenetic.tar.gz` release package + `SHA256SUMS.txt`, verifies SHA-256 before modifying `/opt/dpi-bypass`, backs up and restores on failure, and preserves `user-bypass.txt`, `user-exclude.txt`, and `domains-auto.txt`.
- Hardened `keenetic/install.sh`: replaced `killall nfqws2` with PID-file ownership (`/var/run/nr-break-nfqws2.pid`), preserved existing user lists on reinstall, added TCP port `61088` to match `config/profile.args`, added `status` action, and documented IPv4 (`iptables`) scope.

### Service Safety, Privacy, Spotify & UI
- Avoid stopping `WinDivert` when foreign consumers (`winws`, `goodbyedpi`, `byedpi`) outside NR-BREAK's directory are active.
- Updated `scripts/spotify-proxy.ps1`: backs up original `network.proxy.*` prefs and restores them on `-Disable`, and adds `-CustomProxy host:port` for trusted user proxies.
- Updated `scripts/collect-logs.ps1`: excludes third-party Discord logs by default (opt-in via `-IncludeDiscord`), masks local username/profile paths, and prints a bundle file preview.
- Updated UI status wording from «Защита активна» to explicit service states («Обход активен · служба работает», «Запуск службы...», «Остановка службы...», «Обход отключён»).
- Added Rust unit tests (`cargo test`) and PowerShell updater/rollback tests (`tests/test-updater.ps1`) in CI.

## [1.3.4] - 2026-12-19
- Squashed repository history under `NasaRekkim` and removed legacy tags.
- Added Hunt: Showdown CryCloud domains (`huntshowdown.com`, `crytek.com`, `easy.ac`) and isolated TCP `61088` profile.
- Added `speedtest.net`, `ooklaserver.net`, `catbox.moe`, `files.catbox.moe` to `lists/domains-bypass.txt`.
- Parallel 40-thread Spotify SOCKS5 finder and in-window confirmation modal (`380x640`).
