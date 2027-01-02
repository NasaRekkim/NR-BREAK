# Third-party license texts

- zapret2: [upstream MIT notice at 7ed89108](https://github.com/bol-van/zapret2/blob/7ed89108/docs/LICENSE.txt); covers upstream Lua and files as applicable.
- WinDivert: [upstream v2.2.2 license](https://github.com/basil00/WinDivert/blob/v2.2.2/LICENSE), dual LGPL-3.0/GPL-2.0.
- Cygwin: [official licensing terms](https://cygwin.com/licensing.html), including the Cygwin linking exception. The bundled DLL matches the 3.4.10-1 x86_64 binary package. The included three license texts match the `winsup` license files in the exact source archive.

These notices do not certify compliance of every bundled binary or its transitive components. See [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md). Preserve upstream notices and confirm corresponding sources for the remaining bundled components before any public stable release.

## Cygwin corresponding source

- [Binary package](https://ftp.cvut.cz/mirrors/cygwin.com/x86_64/release/cygwin/cygwin-3.4.10-1.tar.xz) SHA-256: `bb81511484de5e0182b0baefad1bd1abee618fa0656a25b283b0a32ff72ac088`.
- [Corresponding source package](https://ftp.cvut.cz/mirrors/cygwin.com/x86_64/release/cygwin/cygwin-3.4.10-1-src.tar.xz) SHA-256: `ac70af0d4e644732f74946f55f7bafe010bab9b9da39a9327c3f0367f1fa43a2`.
- [CI evidence](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53199123925/artifacts/18425786440). The release workflow verifies both pinned archives, the DLL and the license texts, and includes the unmodified corresponding source archive as a separate release asset.

The evidence verifies matching content from the linked mirror, not a Cygwin package-manager signature or a complete legal assessment.

## WinDivert and zapret2 corresponding sources

- [zapret2 v1.0.9 full release (includes upstream source)](https://github.com/bol-van/zapret2/releases/tag/v1.0.9), archive SHA-256 `00144e38f19ad1a82e5671310fcf854f0a27a7af3a17e2038b027336eb8caac6`.
- [WinDivert v2.2.2 original binary package](https://github.com/basil00/WinDivert/releases/download/v2.2.2/WinDivert-2.2.2-A.zip), SHA-256 `63cb41763bb4b20f600b6de04e991a9c2be73279e317d4d82f237b150c5f3f15`.
- [WinDivert v2.2.2 source](https://github.com/basil00/WinDivert/archive/refs/tags/v2.2.2.tar.gz), SHA-256 `300c1b14e08652e0f8647bf06e9b212f924af76cb2459bd0f88da481c9b08336`. It is included as a separate verified source asset in the release pipeline.

The zapret2 upstream build sets the ASLR flag (DYNAMIC_BASE) on WinDivert.dll using peflags; see the linked [build recipe](https://github.com/bol-van/zapret2/blob/v1.0.9/.github/workflows/build.yml). The release scripts require matching bytes with zapret2's DLL and compare against the original WinDivert DLL after normalizing only the PE checksum and DYNAMIC_BASE bit. No claim is made about other transitive source obligations.

## Rust dependencies

The Windows installer and portable package include `LICENSES/generated-rust/RUST-DEPENDENCY-NOTICES.zip` and its review summary, generated from the exact Cargo registry archives after verification against Cargo.lock. The index records declared license expressions and Windows resolution membership. The versioned release additionally carries `RUST-RECIPROCAL-SOURCES.zip` containing the exact unmodified registry archives with potentially reciprocal or missing declarations, including alternatives and non-Windows dependencies, plus Windows-resolved entries missing conventional notice files. Supplemental upstream notices fetched at recorded VCS commits are separately labeled. This is a conservative evidence bundle, not proof of actual linkage or legal clearance. See [Mozilla's MPL FAQ](https://www.mozilla.org/en-US/MPL/2.0/FAQ/) for the source-availability distinction. Entries without conventional notice files require review of source headers and upstream documentation.

### Reviewed MPL-2.0 license text

The Windows dependency graph includes five MPL-2.0 crates. Four contain conventionally named license files; selectors 0.41.0 instead declares MPL-2.0 in metadata and source-file headers. Its exact source archive is retained in the source ZIP. The separately labeled [full MPL-2.0 text](MPL-2.0.txt) is copied byte-for-byte from the Cargo.lock-verified cssparser 0.38.0 registry archive (SHA-256 `fab3dd6bdab226f1c08630b1dd917e11fcb4ec5e1e020e2c16f83a0a13863e85` for the text). It is not represented as a selectors upstream file. Packaging verifies the text hash and includes it with selectors while preserving the original source headers. The two r-efi entries offer alternative permissive terms and are outside the Windows resolve graph; their exact original archives are also retained, without asserting actual linkage.

The npm lock contains only the Tauri CLI and its platform-specific optional CLI packages, all marked development dependencies. The release packaging does not copy node_modules into the portable ZIP. This is a package scope observation, not a complete assessment of generated output or separately bundled SDK components.

## Tor historical mirror and remaining review

The candidate downloads the official 16.0.4 Expert Bundle rather than redistributing it with the installer. [Official archive](https://archive.torproject.org/tor-package-archive/torbrowser/16.0.4/) and [Tor release announcement](https://blog.torproject.org/new-release-tor-browser-1604/) identify the release (Tor 0.4.9.18, OpenSSL 3.5.10); individual transport and dependency revisions still need mapping to the release's [build recipes](https://gitlab.torproject.org/tpo/applications/tor-browser-build). The archived signature and all six component notice hashes were retained in the [OSS evidence](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53297635200/artifacts/18465518318). The old public tor-bundle asset is still available and was previously matched to the upstream signed archive. The Conjure notices contain LGPL-3.0 terms; a general binary download link is not evidence that corresponding-source and relinking conditions are satisfied. Before retaining or changing the historical mirror, obtain and review the exact release build inputs, component sources, notices and applicable distribution conditions. Preserve existing source availability and records; do not treat removal of a binary as retroactive compliance. This remains an open release gate, not a legal certification. The same applies to transitive bundled native dependencies and any WebView2 SDK redistributable components.

## Microsoft WebView2 native SDK

The locked webview2-com-sys 0.39.1 crate includes nine native WebView2 SDK files for x86, x64 and arm64. [Official NuGet SDK 1.0.3800.47](https://www.nuget.org/packages/Microsoft.Web.WebView2/1.0.3800.47) was downloaded via HTTPS and each file was compared byte-for-byte; all nine match. See the [origin evidence](WebView2-SDK-origin.json) and [original SDK notice](Microsoft-WebView2-SDK-LICENSE.txt), captured from the verified package in [CI](https://github.com/NasaRekkim/NR-BREAK/actions/runs/53323631469/artifacts/18476346971). The notice is distinct from the Rust binding project's MIT notice. Both Windows distribution packages include the SDK notice; the Rust notice ZIP and source archive also include it and its provenance. The packaging script refuses an unreviewed webview2-com-sys version or checksum. This establishes matching SDK file provenance and notice inclusion, not actual linker usage or complete legal certification. The WebView2 runtime itself has separate distribution terms; this check does not assess bundled runtimes or other native dependencies.
