# Dependency audit review

The initial RustSec audit of NR-BREAK v2.1 preparation reported four vulnerabilities in zbus 5.19.0 and zvariant 5.15.1. The lockfile was regenerated using Cargo with zbus 5.19.3 and zvariant 5.15.2; the follow-up audit passed. See [audit](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53193259715).
 
The first audit also reported maintenance notices for zbus_names, zvariant and zvariant_derive, and a yanked field-offset release. A passing vulnerability audit is not a claim that the full dependency graph is maintained or safe on every target. Do not ignore these warnings; review the target-specific dependency chains and upstream fixes before stable release. Do not update to incompatible major versions purely to suppress a warning.

The locked dependency paths are `tauri-plugin-single-instance 2.5.5` → `zbus 5.19.3` → `zbus_names`, `zvariant`, and `zvariant_derive`; `gtk 0.19.0` → `field-offset 0.3.7`. The [published single-instance manifest](https://docs.rs/crate/tauri-plugin-single-instance/2.5.5/source/Cargo.toml) declares zbus for Linux only. RustSec explains that [zbus_names](https://rustsec.org/advisories/RUSTSEC-2026-0371) and [zvariant](https://rustsec.org/advisories/RUSTSEC-2026-0370) were consolidated into zbus 6. Do not force zbus 6 into a dependency requiring 5.x. Monitor compatible upstream plugin/Tauri upgrades. The lockfile inventory is cross-platform; these warnings are not evidence of vulnerabilities in the distributed Windows executable.

The SBOM is a lockfile inventory, inclusive of multiple targets and tooling; it does not prove which crates are linked into a particular binary. The exact upstream binary redistribution obligations remain subject to review.

## Evidence generation

The OSS evidence workflow records declared Cargo package license expressions across targets and a Windows-filtered resolve graph, plus npm lockfile declarations. It flags missing, potentially reciprocal and custom expressions for manual review; this is a heuristic, not a legal decision or a proof of binary linkage. Review upstream license texts, notices, actual linked code, and corresponding-source obligations before stable publication.

The Tor Expert Bundle check obtains the official archive and detached signature, uses the [documented Tor Browser Developers key fingerprint](https://support.torproject.org/tor-browser/getting-started/verifying-tor-browser/), verifies the pinned SHA-256, and compares the mirror byte-for-byte without running the contents. The archive contains component documents under docs/ that were missed by the first filename-only notice scan; the workflow now preserves six exact document files and their checksums. Inspect contents for notices and source obligations; this is not complete license clearance. The mirror verification itself creates a technical download.

## Rust redistribution mitigation

The release workflow verifies each exact Cargo registry archive against its Cargo.lock checksum. It preserves upstream notice files without rewriting them, marks Windows-resolved packages, includes metadata fallback entries where no conventionally named notice exists, and packages original registry source archives for flagged reciprocal/custom or missing expressions. The five MPL packages and two r-efi alternative-license packages are included conservatively, regardless of target. This reduces redistribution risk but does not replace manual review of missing notice files or build/linked component distinctions.

## Follow-up evidence

The [staged Windows build](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53284287101/job/165013933272) verified 446 exact Rust crate archives, of which 277 were in the Windows-filtered resolve graph. 32 lacked conventional notice files, including five Windows-resolved entries: alloc-stdlib 0.3.0, selectors 0.41.0, webview2-com 0.39.1, webview2-com-macros 0.8.1 and webview2-com-sys 0.39.1. The packaging follow-up retains their exact registry sources and attempts supplemental root/package notices at the recorded upstream VCS commit, restricted to the three reviewed repositories. Confirm the scope of any supplemental notice; this is not legal certification.

The [signed Tor archive documents](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53284287066/artifacts/18460830193) contain component licenses, including Conjure's LGPL-3.0 dependency bsbuffer. This corrects the earlier filename-only scan. The new gateway uses only official Tor hosting; the historical mirror asset remains available and needs a separate corresponding-source assessment before any redistribution compliance claim. Routine PR evidence no longer downloads the historical mirror; the manual workflow can compare it if needed.
