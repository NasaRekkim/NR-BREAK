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
