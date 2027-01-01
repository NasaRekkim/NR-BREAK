#!/usr/bin/env python3
"""Verify the exact Cygwin package and corresponding source, without executing it."""
import argparse
import hashlib
import io
from pathlib import Path
import subprocess
import tarfile

ROOT = Path(__file__).resolve().parents[1]
BASE = "https://ftp.cvut.cz/mirrors/cygwin.com/x86_64/release/cygwin/"
BINARY = "cygwin-3.4.10-1.tar.xz"
SOURCE = "cygwin-3.4.10-1-src.tar.xz"
HASHES = {
    BINARY: "bb81511484de5e0182b0baefad1bd1abee618fa0656a25b283b0a32ff72ac088",
    SOURCE: "ac70af0d4e644732f74946f55f7bafe010bab9b9da39a9327c3f0367f1fa43a2",
}
DLL_HASH = "103104a52e5293ce418944725df19e2bf81ad9269b9a120d71d39028e821499b"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def one_file(archive, name):
    matches = [m for m in archive if m.isfile() and m.name.removeprefix("./") == name]
    if len(matches) != 1:
        raise SystemExit(f"Expected exactly one regular member: {name}")
    return archive.extractfile(matches[0]).read()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--offline", action="store_true", help="Verify existing archives without downloading")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for name, digest in HASHES.items():
        path = args.output / name
        if not args.offline:
            subprocess.run(["curl", "--proto", "=https", "--proto-redir", "=https",
                            "--fail", "--location", "--retry", "2", "--connect-timeout", "15",
                            "--max-time", "120", "--max-filesize", "30000000", BASE + name,
                            "-o", str(path)], check=True)
        if sha(path.read_bytes()) != digest:
            raise SystemExit(f"Archive checksum mismatch: {name}")
    local = sha((ROOT / "bin/win/cygwin1.dll").read_bytes())
    with tarfile.open(args.output / BINARY, "r:xz") as archive:
        upstream = sha(one_file(archive, "usr/bin/cygwin1.dll"))
    if local != DLL_HASH or upstream != DLL_HASH:
        raise SystemExit("Packaged DLL does not match the verified Cygwin binary")
    with tarfile.open(args.output / SOURCE, "r:xz") as archive:
        source_tar = one_file(archive, "cygwin-3.4.10-1.src/newlib-cygwin-3.4.10.tar.bz2")
    with tarfile.open(fileobj=io.BytesIO(source_tar), mode="r:bz2") as archive:
        for original, packaged in [
            ("CYGWIN_LICENSE", "Cygwin-CYGWIN_LICENSE.txt"),
            ("COPYING.LIB", "Cygwin-LGPL-3.0.txt"),
            ("COPYING", "Cygwin-GPL-3.0.txt"),
        ]:
            upstream_text = one_file(archive, f"newlib-cygwin/winsup/{original}")
            local_text = (ROOT / "LICENSES" / packaged).read_bytes()
            if upstream_text != local_text:
                raise SystemExit(f"License text differs from corresponding source: {packaged}")
    report = f"Bundled DLL SHA-256: {local}\nMirror DLL SHA-256: {upstream}\nMatch: True\nThree license texts match exact source: True\n"
    (args.output / "dll-comparison.txt").write_text(report)
    (args.output / "archive-sha256.txt").write_text("".join(f"{digest}  {name}\n" for name, digest in HASHES.items()))
    print(report)
    for name, digest in HASHES.items():
        print(f"{digest}  {name}")

if __name__ == "__main__":
    main()
