#!/usr/bin/env python3
"""Compare bundled engine binaries with their declared upstream archives (no execution)."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import struct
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

def pe_normalized(data):
    """Ignore only the PE checksum and the DYNAMIC_BASE flag when comparing builds."""
    buf = bytearray(data)
    if len(buf) < 64 or buf[:2] != b"MZ":
        raise SystemExit("Invalid PE DOS header")
    pe = struct.unpack_from("<I", buf, 0x3c)[0]
    opt = pe + 24
    if len(buf) < opt + 72 or buf[pe:pe+4] != b"PE\0\0":
        raise SystemExit("Invalid PE signature")
    if struct.unpack_from("<H", buf, opt)[0] not in (0x10b, 0x20b):
        raise SystemExit("Unexpected PE optional header")
    flags = struct.unpack_from("<H", buf, opt + 70)[0]
    struct.pack_into("<H", buf, opt + 70, flags & ~0x40)
    struct.pack_into("<I", buf, opt + 64, 0)
    return bytes(buf), flags

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    hashes = {
        ZAPRET: "00144e38f19ad1a82e5671310fcf854f0a27a7af3a17e2038b027336eb8caac6",
        DIVERT: "63cb41763bb4b20f600b6de04e991a9c2be73279e317d4d82f237b150c5f3f15",
        DIVERT_SOURCE: "300c1b14e08652e0f8647bf06e9b212f924af76cb2459bd0f88da481c9b08336",
    }
    for name, url in URLS.items():
        subprocess.run(["curl", "--proto", "=https", "--proto-redir", "=https", "--fail", "--location",
                        "--retry", "2", "--connect-timeout", "15", "--max-time", "180",
                        "--max-filesize", "100000000", url, "-o", str(args.output / name)], check=True)
        if digest((args.output / name).read_bytes()) != hashes[name]:
            raise SystemExit(f"Upstream archive checksum mismatch: {name}")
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
        compare("bin/win/WinDivert.dll", one_tar(archive, "/binaries/windows-x86_64/WinDivert.dll"))
    with zipfile.ZipFile(args.output / DIVERT) as archive:
        compare("bin/win/WinDivert64.sys", one_zip(archive, "/x64/WinDivert64.sys"))
        original = one_zip(archive, "/x64/WinDivert.dll")
        bundled = (ROOT / "bin/win/WinDivert.dll").read_bytes()
        original_norm, original_flags = pe_normalized(original)
        bundled_norm, bundled_flags = pe_normalized(bundled)
        equal = original_norm == bundled_norm and bool(bundled_flags & 0x40)
        report.append(f"WinDivert.dll official versus zapret2: original={digest(original)} bundled={digest(bundled)} original_flags=0x{original_flags:04x} bundled_flags=0x{bundled_flags:04x} equal_except_dynamicbase_and_checksum={equal}")
        if not equal:
            failed.append("WinDivert.dll PE modification verification")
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
