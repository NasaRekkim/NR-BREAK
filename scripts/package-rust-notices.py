#!/usr/bin/env python3
"""Package upstream license texts from checksum-verified, locked Cargo archives."""
import argparse
import hashlib
import json
import pathlib
import re
import tarfile
import tomllib
import zipfile


NOTICE_NAME = re.compile(r"^(?:licen[cs]e|copying|copyright|notice|unlicense|authors|third[-_ ]?party)(?:$|[._ -])", re.I)
RECIPROCAL = re.compile(r"(?<![A-Za-z])(?:A?GPL|LGPL|MPL|EPL|CDDL|OSL|SSPL|BUSL|LicenseRef|CC-BY-SA)", re.I)


def add_bytes(archive, path, data):
    info = zipfile.ZipInfo(path)
    info.compress_type = zipfile.ZIP_DEFLATED
    archive.writestr(info, data)


def crate_path(package):
    root = pathlib.Path(package["manifest_path"]).parent
    if root.parent.parent.name != "src":
        raise ValueError(f"Unexpected Cargo registry path: {root}")
    return root.parent.parent.parent / "cache" / root.parent.name / (root.name + ".crate")


def collect_notices(all_meta, windows_meta, lock_path, output, source_output):
    with open(lock_path, "rb") as f:
        lock = tomllib.load(f)
    checksums = {(p["name"], p["version"], p.get("source")): p.get("checksum") for p in lock["package"]}
    windows_ids = {node["id"] for node in windows_meta["resolve"]["nodes"]}
    output.mkdir(parents=True, exist_ok=True)
    source_output.parent.mkdir(parents=True, exist_ok=True)
    rows = []
    missing = []
    source_names = []
    with zipfile.ZipFile(output / "RUST-DEPENDENCY-NOTICES.zip", "w") as notices, zipfile.ZipFile(source_output, "w") as sources:
        for p in sorted(all_meta["packages"], key=lambda p: (p["name"], p["version"], p["id"])):
            if p["id"] in all_meta["workspace_members"]:
                continue
            name, version = p["name"], p["version"]
            prefix = f"{name}-{version}"
            if not re.fullmatch(r"[A-Za-z0-9_.+-]+", prefix):
                raise ValueError(f"Unexpected package name/version: {prefix}")
            if not (p.get("source") or "").startswith("registry+"):
                raise ValueError(f"Unreviewed non-registry dependency: {prefix}")
            checksum = checksums.get((name, version, p["source"]))
            archive = crate_path(p)
            raw = archive.read_bytes()
            if not checksum or hashlib.sha256(raw).hexdigest() != checksum:
                raise ValueError(f"Cargo.lock checksum mismatch: {prefix}")
            license_file = p.get("license_file")
            if license_file:
                declared = pathlib.Path(license_file)
                if declared.is_absolute():
                    declared = declared.relative_to(pathlib.Path(p["manifest_path"]).parent)
                license_file = declared.as_posix()
            entries = []
            fallback = []
            with tarfile.open(archive, "r:gz") as tar:
                for member in tar:
                    path = pathlib.PurePosixPath(member.name)
                    if not member.isfile():
                        continue
                    if path.is_absolute() or ".." in path.parts or "\\" in member.name or not path.parts or path.parts[0] != prefix:
                        raise ValueError(f"Unexpected archive path: {member.name}")
                    relative = pathlib.PurePosixPath(*path.parts[1:]).as_posix()
                    if relative == license_file or NOTICE_NAME.match(path.name):
                        stream = tar.extractfile(member)
                        add_bytes(notices, f"crates/{prefix}/{relative}", stream.read())
                        entries.append(relative)
                    elif len(path.parts) == 2 and (path.name.lower().startswith("readme") or path.name == "Cargo.toml"):
                        stream = tar.extractfile(member)
                        fallback.append((relative, stream.read()))
            if not entries:
                missing.append(prefix)
                for relative, data in fallback:
                    add_bytes(notices, f"crates/{prefix}/{relative}", data)
            expression = p.get("license")
            if not expression or RECIPROCAL.search(expression):
                add_bytes(sources, f"crates/{prefix}.crate", raw)
                source_names.append(prefix)
            rows.append(dict(name=name, version=version, source=p["source"], checksum=checksum, license=expression,
                             windows_resolved=p["id"] in windows_ids, license_file=license_file,
                             notices=sorted(entries), fallback_metadata_only=not bool(entries)))
        index = json.dumps(rows, indent=2, ensure_ascii=False) + "\n"
        add_bytes(notices, "INDEX.json", index.encode())
        add_bytes(sources, "INDEX.json", index.encode())
        add_bytes(sources, "README.txt", ("Unmodified Cargo registry archives. SHA-256 values are in INDEX.json. "
                  "A .crate is a gzip-compressed tar archive. Includes potentially reciprocal or missing license declarations, "
                  "even when not in the Windows resolve graph. Alternative license expressions are not a copyleft finding.\n").encode())
    summary = [
        "# Rust dependency notices", "",
        "The ZIP contains unmodified upstream notice files from Cargo registry archives verified against Cargo.lock.",
        "The index records declared licenses, source checksums, and Windows-filtered resolution membership.",
        "It is intentionally broader than the linked Windows executable: tooling, optional and other platform entries can be present.",
        "Sources for packages flagged for manual review are published as RUST-RECIPROCAL-SOURCES.zip alongside the same versioned release.",
        "See https://github.com/NasaRekkim/NR-BREAK/releases for release assets. This is evidence, not legal certification.", "",
        f"Packages checked: {len(rows)}; Windows-resolved: {sum(p['windows_resolved'] for p in rows)}.",
        f"Source archives retained: {len(source_names)}.", "",
        "## Packages without conventionally named notice files", "",
        "The index marks these entries and includes root README/Cargo.toml where available. Review embedded source headers and upstream notices.",
        *(f"- {name}" for name in missing),
        "", "## Source archives retained", "", *(f"- {name}" for name in source_names), ""
    ]
    report = "\n".join(summary)
    (output / "README.md").write_text(report, encoding="utf-8")
    print(report)
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--all", required=True, type=pathlib.Path)
    parser.add_argument("--windows", required=True, type=pathlib.Path)
    parser.add_argument("--lock", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--sources", required=True, type=pathlib.Path)
    args = parser.parse_args()
    collect_notices(json.loads(args.all.read_text(encoding="utf-8-sig")), json.loads(args.windows.read_text(encoding="utf-8-sig")),
                    args.lock, args.output, args.sources)


if __name__ == "__main__":
    main()
