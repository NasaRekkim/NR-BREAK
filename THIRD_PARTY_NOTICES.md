# Third-Party Notices

NR-BREAK is licensed under the MIT License ([LICENSE](LICENSE)). It bundles or downloads the following third-party components under their respective open-source licenses:

| Component | Version / Commit | License | Upstream | SHA256 (in repo) |
| :--- | :--- | :--- | :--- | :--- |
| **winws2** (`bin/win/winws2.exe`) | `v1.0.9` (`7ed89108`) | MIT | https://github.com/bol-van/zapret2 | `9f03a077ddf22cc5704176bd5c2bcbf54246f83bf3f04d001301f91e2408ed2d` |
| **nfqws2** (`bin/linux-arm64/nfqws2`) | `v1.0.9` (`7ed89108`) | MIT | https://github.com/bol-van/zapret2 | `adfab62bed1d16c8994968413efbfabef399eca09f6f542466d44857eb2f0484` |
| **nfqws2** (`bin/linux-mipsel/nfqws2`) | `v1.0.9` (`7ed89108`) | MIT | https://github.com/bol-van/zapret2 | `af0c90134f18e904793f1f3ef4e897964b3d5a61dd142e4d0d71343030b40de3` |
| **WinDivert64.sys** (`bin/win/WinDivert64.sys`) | `2.2.2` | LGPLv3 / GPLv2 | https://github.com/basil00/Divert | `8da085332782708d8767bcace5327a6ec7283c17cfb85e40b03cd2323a90ddc2` |
| **WinDivert.dll** (`bin/win/WinDivert.dll`) | `2.2.2`, zapret2 package (ASLR flag adaptation) | LGPLv3 / GPLv2 | https://github.com/basil00/Divert | `16abd6a029e65557c6a309bea7b13bf81fff4e193567582e1cddbf6719f323e0` |
| **cygwin1.dll** (`bin/win/cygwin1.dll`) | `3.4.10-1` | LGPLv3+ | https://cygwin.com/ | `103104a52e5293ce418944725df19e2bf81ad9269b9a120d71d39028e821499b` |
| **Tor Expert Bundle** (downloaded on demand) | `16.0.4` (bundle release) | Multiple upstream licenses; see upstream `docs/*.txt` | https://www.torproject.org/ | `a604c095282582fb7a466a47c945715f0ea148cbe8bbfe71a070970c702dbbd9` |
| **lyrebird** (Snowflake PT, inside Tor bundle) | Included in bundle `16.0.4` (individual version not established here) | BSD (component; inspect corresponding upstream notices) | https://gitlab.torproject.org/tpo/anti-censorship/pluggable-transports/lyrebird | — |

See [LICENSES](LICENSES/README.md) for upstream license texts. The bundled Cygwin DLL was matched byte-for-byte to the x86_64 Cygwin 3.4.10-1 binary package, and the three included Cygwin license texts were matched to its corresponding source. See [LICENSES](LICENSES/README.md) for source access and verification. The zapret2 v1.0.9 package is also the distribution source of the Windows DLL with the ASLR adaptation documented in the upstream [build workflow](https://github.com/bol-van/zapret2/blob/v1.0.9/.github/workflows/build.yml). The release pipeline checks that package against the bundled DLL and checks for differences beyond the PE ASLR flag and checksum against the official WinDivert release. The Tor archive contains upstream documents under `docs/` (Tor, Lyrebird, Conjure, OpenSSL, libevent and zlib); the evidence workflow preserves their exact bytes from the signed archive. The gateway retains them during verified cache preparation. The extracted Conjure notices contain LGPL-3.0 terms for github.com/sergeyfrolov/bsbuffer. Release candidates no longer download from the project's legacy Tor mirror, instead using official Tor distribution/archive servers. Historical mirror redistribution and any corresponding-source obligations remain under review; the old public asset has not been removed. Other bundled/transitive redistribution obligations remain subject to review; this inventory is not a complete license assessment.

This project is not affiliated with Discord, Spotify, Telegram, YouTube, Valve, Crytek, or any other third-party service.

Microsoft WebView2: the native SDK files from the locked webview2-com-sys 0.39.1 crate match Microsoft.Web.WebView2 1.0.3800.47. The SDK's separate copyright notice and redistribution terms are preserved in [LICENSES/Microsoft-WebView2-SDK-LICENSE.txt](LICENSES/Microsoft-WebView2-SDK-LICENSE.txt); see [the verified origin record](LICENSES/WebView2-SDK-origin.json). This is separate from the MIT Rust binding project's license and from the WebView2 runtime.
