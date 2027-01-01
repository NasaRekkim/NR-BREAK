#!/usr/bin/env python3
"""Generate an SPDX 2.3 dependency inventory from the committed lockfiles.

The inventory covers packages in the lockfiles and explicitly listed bundled engines.
It is not a binary composition scan or a complete license assessment.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import re
import tomllib

ROOT = pathlib.Path(__file__).resolve().parents[1]
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    version = (ROOT / "VERSION").read_text().strip()
    lock = ROOT / "app/src-tauri/Cargo.lock"
    npm = ROOT / "app/package-lock.json"
    notices = ROOT / "THIRD_PARTY_NOTICES.md"
    fingerprint = hashlib.sha256(b"".join(p.read_bytes() for p in (lock, npm, notices))).hexdigest()
    packages = []
    relationships = []
    def add(name, ver, download="NOASSERTION", license_declared="NOASSERTION", checksum=None, purl=None, comment=None):
        ident = "SPDXRef-Package-" + str(len(packages) + 1)
        item = {"SPDXID": ident, "name": name, "versionInfo": ver, "downloadLocation": download,
                "filesAnalyzed": False, "licenseConcluded": "NOASSERTION",
                "licenseDeclared": license_declared, "copyrightText": "NOASSERTION"}
        if checksum:
            item["checksums"] = [{"algorithm": "SHA256", "checksumValue": checksum}]
        if purl:
            item["externalRefs"] = [{"referenceCategory": "PACKAGE-MANAGER", "referenceType": "purl", "referenceLocator": purl}]
        if comment:
            item["comment"] = comment
        packages.append(item)
        return ident

    root_id = add("NR-BREAK", version, "https://github.com/NasaRekkim/NR-BREAK", "MIT")
    relationships.append({"spdxElementId": "SPDXRef-DOCUMENT", "relationshipType": "DESCRIBES", "relatedSpdxElement": root_id})
    for p in tomllib.loads(lock.read_text())["package"]:
        if p["name"] == "nr-break" and p["version"] == version:
            continue
        name, ver = p["name"], p["version"]
        ident = add(name, ver, p.get("source", "NOASSERTION").removeprefix("registry+"),
                    checksum=p.get("checksum"), purl=f"pkg:cargo/{name}@{ver}",
                    comment="Cargo.lock inventory; may be target-specific or build-only.")
        relationships.append({"spdxElementId": root_id, "relationshipType": "DEPENDS_ON", "relatedSpdxElement": ident})
    for path, p in json.loads(npm.read_text())["packages"].items():
        if not path:
            continue
        name = path.split("node_modules/")[-1]
        ver = p["version"]
        license_text = p.get("license", "NOASSERTION")
        ident = add(name, ver, p.get("resolved", "NOASSERTION"), license_text,
                    purl=f"pkg:npm/{name.replace('@', '%40')}@{ver}",
                    comment="npm lockfile inventory; may be platform-specific or build-only.")
        relationships.append({"spdxElementId": ident, "relationshipType": "BUILD_DEPENDENCY_OF", "relatedSpdxElement": root_id})
    bundled = {
        "bin/win/winws2.exe": ("zapret2 winws2", "1.0.9", "MIT", "https://github.com/bol-van/zapret2"),
        "bin/linux-arm64/nfqws2": ("zapret2 nfqws2 arm64", "1.0.9", "MIT", "https://github.com/bol-van/zapret2"),
        "bin/linux-mipsel/nfqws2": ("zapret2 nfqws2 mipsel", "1.0.9", "MIT", "https://github.com/bol-van/zapret2"),
        "bin/win/WinDivert64.sys": ("WinDivert driver", "2.2.2", "LGPL-3.0-only OR GPL-2.0-only", "https://github.com/basil00/Divert"),
        "bin/win/WinDivert.dll": ("WinDivert DLL", "2.2.2", "LGPL-3.0-only OR GPL-2.0-only", "https://github.com/basil00/WinDivert"),
        "bin/win/cygwin1.dll": ("Cygwin DLL", "3.4.10-1", "NOASSERTION", "https://cygwin.com/"),
    }
    notices_text = notices.read_text()
    for path, (name, ver, lic, url) in bundled.items():
        digest = hashlib.sha256((ROOT / path).read_bytes()).hexdigest()
        rows = [r for r in notices_text.splitlines() if f"`{path}`" in r]
        if len(rows) != 1 or not re.search(r"\b" + digest + r"\b", rows[0], re.IGNORECASE):
            raise SystemExit(f"Bundled binary hash not matched to its notice: {path}")
        ident = add(name, ver, url, lic, checksum=digest, comment=path + "; license/source claims per third-party notices, not a binary scan.")
        relationships.append({"spdxElementId": root_id, "relationshipType": "CONTAINS", "relatedSpdxElement": ident})
    doc = {"spdxVersion": "SPDX-2.3", "dataLicense": "CC0-1.0", "SPDXID": "SPDXRef-DOCUMENT",
           "name": f"NR-BREAK-{version}-dependency-inventory",
           "documentNamespace": f"https://github.com/NasaRekkim/NR-BREAK/sbom/{version}/{fingerprint}",
           "creationInfo": {"creators": ["Tool: NR-BREAK-lockfile-sbom"], "created": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")},
           "documentComment": "Lockfile and declared bundled binary inventory; not a full composition or license scan. Contains dependencies for multiple targets; not all are shipped.",
           "packages": packages, "relationships": relationships}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {len(packages)} package records: {args.output}")

if __name__ == "__main__":
    main()
