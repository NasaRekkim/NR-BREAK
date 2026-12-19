# Contributing

1. Fork the repository and create a branch from `main`.
2. Keep all DPI strategies in `config/profile.args` (do not duplicate flags in `.bat` or `.ps1` files).
3. Ensure `cargo fmt --check`, `cargo clippy -- -D warnings`, PowerShell syntax checks, and `winws2.exe @winws2.conf --dry-run` pass in CI.
4. Open a Pull Request describing what was tested and on which ISP/OS.
