# NR-BREAK v2.0 Architecture

NR-BREAK v2 separates the **control plane** (configuration, lifecycle, integrity verification, diagnostics, UI) from the **packet engine** (`zapret2` `winws2` / `nfqws2`).

## Layered Structure

```text
+-------------------------------------------------------------------+
|  Tauri v2 UI (app/ui/index.html + app/ui/app.js)                  |
|  - Strict CSP, no innerHTML, explicit 5-state service model       |
|  - Clear separation: Core (Stable) vs Optional / Experimental     |
+-------------------------------------------------------------------+
                                 | IPC Commands (src/main.rs)
+-------------------------------------------------------------------+
|  NR-BREAK Control Library (app/src-tauri/src/lib.rs -> nr_break)  |
|  - engine.rs      : EngineAdapter trait + EngineController        |
|  - config.rs      : Windows/Keenetic profile & torrc rendering    |
|  - manifest.rs    : SHA256SUMS parser & digest verification       |
|  - state.rs       : Locale-independent states & feature tiers     |
|  - diagnostics.rs : HTTP/TLS reachability + privacy-aware logs    |
|  - updater.rs     : SemVer release check                          |
|  - gateway.rs     : Optional Tor + Snowflake adapter              |
|  - spotify.rs     : Experimental opt-in Spotify SOCKS5 helper     |
+-------------------------------------------------------------------+
                                 | EngineAdapter trait
+-------------------------------------------------------------------+
|  Zapret2Adapter (v1.0.9)                                          |
|  - Windows : service.rs -> win-dpi-bypass (winws2.exe + WinDivert)|
|  - Keenetic: keenetic/install.sh -> nfqws2 + iptables (IPv4)      |
+-------------------------------------------------------------------+
```

## Feature Tiers

| Tier | Components | Notes |
| :--- | :--- | :--- |
| **Stable** | DPI bypass (`winws2`/`nfqws2`), verified updaters (`SHA256SUMS.txt` + rollback), user lists (`user-bypass.txt` / `user-exclude.txt`), privacy-aware diagnostics | Covered by CI (`cargo test --locked`, `tests/test-updater.ps1`, `--dry-run`, binary SHA-256 verification). |
| **Optional** | Tor + Snowflake gateway (`127.0.0.1:9050`) | Off by default; downloads `Tor Expert Bundle 16.0.4` on demand with SHA-256 verification and shared `config/torrc.template`. |
| **Experimental** | Spotify SOCKS5 helper (`scripts/spotify-proxy.ps1`) | Off by default; requires user-supplied trusted proxy (`-CustomProxy`), backs up and restores original `prefs` on `-Disable`. |

## Platform Support Matrix

| Capability | Windows 10/11 (x64) | Keenetic (OPKG / Entware `arm64`, `mipsel`) |
| :--- | :--- | :--- |
| Core DPI engine | `winws2.exe` (`zapret2 v1.0.9`) | `nfqws2` (`zapret2 v1.0.9`) |
| Shared `config/profile.args` | Full (`--wf-*` + Lua profiles) | Filtered (strips `--wf-*`, uses `iptables`) |
| Hunt: Showdown TCP `61088` | Supported | Supported (`iptables` multiport) |
| IPv6 interception | Supported by `WinDivert` | **Not supported** (`iptables` IPv4-only) |
| Verified update + rollback | `scripts/update.ps1` (`SHA256SUMS.txt`) | `keenetic/update.sh` (`-keenetic.tar.gz` + `SHA256SUMS.txt`) |
| Process isolation | Own path filtering + foreign WinDivert guard | Dedicated PID file `/var/run/nr-break-nfqws2.pid` |
