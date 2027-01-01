#!/usr/bin/env python3
"""Compare bundled engine binaries with their declared upstream archives (no execution)."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import tarfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ZAPRET = "zapret2-v1.0.9.tar.gz"
DIVERT = "WinDivert-2.2.2-A.zip"
DIVERT_SOURCE = "WinDivert-v2.2.2-source.tar.gz"
URLS = {
    ZAPRET: "https://github.com/bol-van/zapret2/releases/download/v1.0.9/zapret2-v1.0.9.tar.gz",
    DIVERT: "https://github.com/basil00/WinDivert/releases/download/v2.2.2/WinDivert-2.2.2-A.zip",
    DIVERT_SOURCE: "https://github.com/basil00/WinDivert/archive/refs/tags/v2.2.2.tar.gz",
}

def digest(data):
    return hashlib.sha256(data).hexdigest()

def one_tar(archive, suffix):
    members = [m for m in archive if m.isfile() and m.name.endswith(suffix)]
    if len(members) != 1:
        raise SystemExit(f"Expected one upstream tar member ending {suffix}, found {len(members)}")
    return archive.extractfile(members[0]).read()

def one_zip(archive, suffix):
    members = [m for m in archive.infolist() if not m.is_dir() and m.filename.endswith(suffix)]
    if len(members) != 1:
        raise SystemExit(f"Expected one upstream zip member ending {suffix}, found {len(members)}")
    return archive.read(members[0])

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for name, url in URLS.items():
        subprocess.run(["curl", "--proto", "=https", "--proto-redir", "=https", "--fail", "--location",
                        "--retry", "2", "--connect-timeout", "15", "--max-time", "180",
                        "--max-filesize", "100000000", url, "-o", str(args.output / name)], check=True)
    report = []
    failed = []
    def compare(path, data):
        local = digest((ROOT / path).read_bytes())
        upstream = digest(data)
        equal = local == upstream
        report.append(f"{path}: bundled={local} upstream={upstream} match={equal}")
        if not equal:
            failed.append(path)
    with tarfile.open(args.output / ZAPRET, "r:gz") as archive:
        for path, suffix in [
            ("bin/win/winws2.exe", "/binaries/windows-x86_64/winws2.exe"),
            ("bin/linux-arm64/nfqws2", "/binaries/linux-arm64/nfqws2"),
            ("bin/linux-mipsel/nfqws2", "/binaries/linux-mipsel/nfqws2"),
        ]:
            compare(path, one_tar(archive, suffix))
        compare("LICENSES/zapret2-MIT.txt", one_tar(archive, "/docs/LICENSE.txt"))
    with zipfile.ZipFile(args.output / DIVERT) as archive:
        for path in ["bin/win/WinDivert.dll", "bin/win/WinDivert64.sys"]:
            compare(path, one_zip(archive, "/x64/" + Path(path).name))
    with tarfile.open(args.output / DIVERT_SOURCE, "r:gz") as archive:
        compare("LICENSES/WinDivert-LICENSE.txt", one_tar(archive, "WinDivert-2.2.2/LICENSE"))
    report.extend(f"{name}: sha256={digest((args.output / name).read_bytes())}" for name in URLS)
    result = "\n".join(report) + "\n"
    (args.output / "engine-comparison.txt").write_text(result)
    print(result)
    if failed:
        raise SystemExit("Upstream mismatch: " + ", ".join(failed))

if __name__ == "__main__":
    main()
