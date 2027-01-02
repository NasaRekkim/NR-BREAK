#!/usr/bin/env python3
"""Package upstream license texts from checksum-verified, locked Cargo archives."""
import argparse
import hashlib
import json
import pathlib
import re
import tarfile
import tomllib
import urllib.error
import urllib.request
import zipfile


NOTICE_NAME = re.compile(r"^(?:licen[cs]e|copying|copyright|notice|unlicense|authors|third[-_ ]?party)(?:$|[._ -])", re.I)
MPL_TEXT_SHA256 = "fab3dd6bdab226f1c08630b1dd917e11fcb4ec5e1e020e2c16f83a0a13863e85"
MPL_TEXT_ORIGIN = "cssparser-0.38.0.crate:LICENSE (Cargo.lock-verified source)"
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


# Only these manually reviewed upstream repositories may be queried for supplemental
# notices when the published crate contains no conventional license file.
UPSTREAM = {
    "https://github.com/dropbox/rust-alloc-no-stdlib": "dropbox/rust-alloc-no-stdlib",
    "https://github.com/servo/stylo": "servo/stylo",
    "https://github.com/wravery/webview2-rs": "wravery/webview2-rs",
}


def supplement_notice(package, vcs, prefix, notices):
    repo = UPSTREAM.get((package.get("repository") or "").rstrip("/"))
    commit = (vcs or {}).get("git", {}).get("sha1", "")
    if not repo or not re.fullmatch(r"[a-fA-F0-9]{40}", commit) or (vcs or {}).get("git", {}).get("dirty"):
        return []
    subdir = pathlib.PurePosixPath((vcs or {}).get("path_in_vcs", ""))
    paths = [pathlib.PurePosixPath(".")]
    if subdir.parts and not subdir.is_absolute() and ".." not in subdir.parts:
        paths.insert(0, subdir)
    found = []
    for path in paths:
        for name in ("LICENSE", "LICENSE.md", "LICENSE.txt", "LICENSE-MIT", "COPYING"):
            rel = (path / name).as_posix()
            url = f"https://raw.githubusercontent.com/{repo}/{commit}/{rel}"
            try:
                with urllib.request.urlopen(url, timeout=12) as response:
                    data = response.read(512 * 1024 + 1)
                if not data or len(data) > 512 * 1024:
                    continue
            except (OSError, urllib.error.URLError):
                continue
            add_bytes(notices, f"upstream/{prefix}/{rel}", data)
            found.append(dict(url=url, sha256=hashlib.sha256(data).hexdigest()))
            break
        if found:
            break
    return found


def add_canonical_mpl_notice(package, entries, prefix, notices):
    # selectors publishes MPL source headers but no conventional full license file.
    # This is the identical full MPL text verified from cssparser, not a purported
    # selectors upstream file or a substitute for its original source headers.
    if entries or package.get("license") != "MPL-2.0":
        return None
    if (package["name"], package["version"]) != ("selectors", "0.41.0"):
        return None
    data = (pathlib.Path(__file__).resolve().parents[1] / "LICENSES" / "MPL-2.0.txt").read_bytes()
    if hashlib.sha256(data).hexdigest() != MPL_TEXT_SHA256:
        raise ValueError("Canonical MPL-2.0 text checksum mismatch")
    path = f"canonical/{prefix}/MPL-2.0.txt"
    add_bytes(notices, path, data)
    return dict(path=path, origin=MPL_TEXT_ORIGIN, sha256=MPL_TEXT_SHA256)


WEBVIEW2_CRATE_SHA256 = "b3a07132775117d6065853d9d1178157b8c90e228de47129d6bce2c7edebedfb"
WEBVIEW2_NOTICE_SHA256 = "0af8f1b807512aae39c2ac1aa4d0cae65cabecb6fd554b8439a5162a0d6eca55"


def add_webview2_sdk_notice(package, crate_checksum, notices, sources):
    if package["name"] != "webview2-com-sys":
        return None
    if package["version"] != "0.39.1" or crate_checksum != WEBVIEW2_CRATE_SHA256:
        raise ValueError("Unreviewed WebView2 native SDK crate; repeat origin and license review")
    folder = pathlib.Path(__file__).resolve().parents[1] / "LICENSES"
    notice = (folder / "Microsoft-WebView2-SDK-LICENSE.txt").read_bytes()
    if hashlib.sha256(notice).hexdigest() != WEBVIEW2_NOTICE_SHA256:
        raise ValueError("Microsoft WebView2 SDK notice checksum mismatch")
    evidence = (folder / "WebView2-SDK-origin.json").read_bytes()
    record = json.loads(evidence)
    if (record["crate_sha256"] != crate_checksum or record["license_sha256"] != WEBVIEW2_NOTICE_SHA256
            or record["sdk_version"] != "1.0.3800.47" or len(record["matched_files"]) != 9):
        raise ValueError("Unexpected WebView2 SDK evidence")
    path = "native/webview2-com-sys-0.39.1/Microsoft-WebView2-SDK-LICENSE.txt"
    for archive in (notices, sources):
        add_bytes(archive, path, notice)
        add_bytes(archive, "native/webview2-com-sys-0.39.1/WebView2-SDK-origin.json", evidence)
    return dict(path=path, sdk_version=record["sdk_version"], sha256=WEBVIEW2_NOTICE_SHA256,
                sdk_url=record["sdk_url"], sdk_sha256=record["sdk_sha256"])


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
            native_sdk = add_webview2_sdk_notice(p, checksum, notices, sources)
            license_file = p.get("license_file")
            if license_file:
                declared = pathlib.Path(license_file)
                if declared.is_absolute():
                    declared = declared.relative_to(pathlib.Path(p["manifest_path"]).parent)
                license_file = declared.as_posix()
            entries = []
            fallback = []
            vcs = None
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
                    elif len(path.parts) == 2 and (path.name.lower().startswith("readme") or path.name in ("Cargo.toml", ".cargo_vcs_info.json")):
                        stream = tar.extractfile(member)
                        data = stream.read()
                        fallback.append((relative, data))
                        if path.name == '.cargo_vcs_info.json':
                            vcs = json.loads(data)
            supplemental = []
            canonical = add_canonical_mpl_notice(p, entries, prefix, notices)
            if not entries:
                missing.append(prefix)
                for relative, data in fallback:
                    add_bytes(notices, f"crates/{prefix}/{relative}", data)
                if p["id"] in windows_ids:
                    supplemental = supplement_notice(p, vcs, prefix, notices)
            expression = p.get("license")
            if not expression or RECIPROCAL.search(expression) or (not entries and p['id'] in windows_ids):
                add_bytes(sources, f"crates/{prefix}.crate", raw)
                source_names.append(prefix)
            rows.append(dict(name=name, version=version, source=p["source"], checksum=checksum, license=expression,
                             windows_resolved=p["id"] in windows_ids, license_file=license_file,
                             notices=sorted(entries), fallback_metadata_only=not bool(entries), supplemental_notices=supplemental, canonical_license_text=canonical, native_sdk_notice=native_sdk))
        index = json.dumps(rows, indent=2, ensure_ascii=False) + "\n"
        add_bytes(notices, "INDEX.json", index.encode())
        add_bytes(sources, "INDEX.json", index.encode())
        add_bytes(sources, "README.txt", ("Unmodified Cargo registry archives. SHA-256 values are in INDEX.json. "
                  "A .crate is a gzip-compressed tar archive. Includes potentially reciprocal or missing license declarations, "
                  "even when not in the Windows resolve graph, plus Windows graph entries missing conventional notice files. Alternative license expressions are not a copyleft finding. The WebView2 native SDK notice and origin evidence accompany its retained crate.\n").encode())
    summary = [
        "# Rust dependency notices", "",
        "The ZIP contains unmodified upstream notice files from Cargo registry archives verified against Cargo.lock, separately labeled supplemental notices, a pinned canonical MPL license text where explicitly reviewed, and the separately verified Microsoft WebView2 native SDK notice.",
        "The index records declared licenses, source checksums, and Windows-filtered resolution membership.",
        "It is intentionally broader than the linked Windows executable: tooling, optional and other platform entries can be present.",
        "Sources for packages flagged for manual review are published as RUST-RECIPROCAL-SOURCES.zip alongside the same versioned release.",
        "See https://github.com/NasaRekkim/NR-BREAK/releases for release assets. This is evidence, not legal certification.", "",
        f"Packages checked: {len(rows)}; Windows-resolved: {sum(p['windows_resolved'] for p in rows)}.",
        f"Source archives retained: {len(source_names)}.",
        f"Windows entries missing conventional notices: {sum(p['windows_resolved'] and p['fallback_metadata_only'] for p in rows)}; supplemental upstream notice references: {sum(bool(p['supplemental_notices']) for p in rows)}; canonical license texts: {sum(bool(p['canonical_license_text']) for p in rows)}.", "",
        "## Packages without conventionally named notice files", "",
        "The index marks these entries and includes root README/Cargo.toml/VCS metadata where available. For missing Windows entries, original registry source is also included. Supplemental upstream notice files pinned to the crate VCS commit and separately sourced canonical full license texts are marked separately; confirm applicability.",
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
