# Privacy and diagnostic data

NR-BREAK manages networking components locally. Network operations, including reachability tests, release checks, optional gateway checks and user-selected proxy connections, can disclose IP addresses and related metadata to their respective destinations.

- Gateway startup checks local bootstrap state without an automatic external-IP lookup. The explicit IP test still contacts its configured service via Tor.
- A user-selected proxy is operated by its owner, not NR-BREAK. Only configure a proxy you trust.
- DNS settings may be changed only after explicit user consent in the revised installer. Custom DNS providers receive DNS requests; review provider policies before enabling them.
- Diagnostic bundles can contain local paths, network configuration, hostnames, process information, system events and domain lists. Existing path masking and exclusion of Discord logs by default do not guarantee anonymization. Inspect bundles and remove sensitive information before uploading or sharing.
- Do not place account credentials, tokens, private keys or personal information in public issue reports.

This document describes known data flows in the repository; it is not a comprehensive privacy certification. Report privacy and security concerns privately using the process in [SECURITY.md](SECURITY.md).
