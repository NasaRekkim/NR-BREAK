# Contributing

Thank you for helping maintain NR-BREAK.

1. Fork the repository, create a focused branch from `main`, and describe the problem or improvement in an issue before a major change.
2. Keep shared configuration in its existing source of truth. Do not duplicate settings without tests.
3. Build with locked dependencies and run `cargo fmt --check`, `cargo clippy --locked -- -D warnings`, `cargo test --locked`, and the PowerShell tests from `tests/`. Use the existing GitHub Actions checks as the reference.
4. Include tests and a clear statement of which platforms were actually exercised. Do not claim unsupported platforms or publish real private network data.
5. For bundled upstream components, document version, source, hashes, authorship, and the applicable licenses. Do not submit secrets or executable files of unknown origin.
6. Open a pull request describing the motivation, changes, test results and outstanding limitations. Security findings should be reported privately using [SECURITY.md](SECURITY.md).

Keep reviews respectful and focused on the technical issue.
