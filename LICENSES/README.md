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
