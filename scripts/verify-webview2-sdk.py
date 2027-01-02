#!/usr/bin/env python3
"""Compare the locked webview2-com-sys native SDK files with Microsoft's NuGet package."""
import argparse
import hashlib
import io
import json
import pathlib
import tarfile
import tomllib
import urllib.request
import zipfile

CRATE_VERSION = "0.39.1"
SDK_VERSION = "1.0.3800.47"
SDK_URL = (
    "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/"
    f"{SDK_VERSION}/microsoft.web.webview2.{SDK_VERSION}.nupkg"
)
ARCHES = ("arm64", "x64", "x86")
FILES = ("WebView2Loader.dll", "WebView2Loader.dll.lib", "WebView2LoaderStatic.lib")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def compare_sdk(crate, sdk):
    matches = []
    with tarfile.open(fileobj=io.BytesIO(crate), mode="r:gz") as tar, zipfile.ZipFile(io.BytesIO(sdk)) as nuget:
        names = nuget.namelist()
        for arch in ARCHES:
            for leaf in FILES:
                name = f"webview2-com-sys-{CRATE_VERSION}/{arch}/{leaf}"
                member = tar.getmember(name)
                if not member.isfile():
                    raise ValueError(f"Not a regular crate file: {name}")
                data = tar.extractfile(member).read()
                # Allow multiple paths to identical SDK files; never infer equality from a name alone.
                candidates = [p for p in names if pathlib.PurePosixPath(p).name.casefold() == leaf.casefold()]
                exact = [p for p in candidates if nuget.read(p) == data]
                if not exact:
                    raise ValueError(f"No byte-identical official SDK file for {name}")
                matches.append(dict(crate_path=name, sdk_paths=exact, sha256=sha(data)))
        licenses = [p for p in names if p.casefold() in ("license.txt", "license", "license.md")]
        if len(licenses) != 1:
            raise ValueError(f"Unexpected NuGet root license file: {licenses}")
        license_bytes = nuget.read(licenses[0])
        if b"Microsoft Corporation" not in license_bytes or not license_bytes.strip():
            raise ValueError("Unexpected SDK license content")
        return matches, licenses[0], license_bytes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--metadata", type=pathlib.Path, required=True)
    parser.add_argument("--lock", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    packages = json.loads(args.metadata.read_text(encoding="utf-8-sig"))["packages"]
    package = next(p for p in packages if p["name"] == "webview2-com-sys" and p["version"] == CRATE_VERSION)
    lock = tomllib.loads(args.lock.read_text(encoding="utf-8"))
    locked = next(p for p in lock["package"] if p["name"] == package["name"] and p["version"] == CRATE_VERSION
                  and p["source"] == package["source"])
    root = pathlib.Path(package["manifest_path"]).parent
    crate = (root.parent.parent.parent / "cache" / root.parent.name / (root.name + ".crate")).read_bytes()
    if sha(crate) != locked["checksum"]:
        raise ValueError("Cargo.lock archive checksum mismatch")
    with urllib.request.urlopen(SDK_URL, timeout=60) as response:
        sdk = response.read(32 * 1024 * 1024 + 1)
    if len(sdk) > 32 * 1024 * 1024:
        raise ValueError("Unexpected SDK package size")
    matches, license_path, license_bytes = compare_sdk(crate, sdk)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "Microsoft-WebView2-SDK-LICENSE.txt").write_bytes(license_bytes)
    result = dict(crate_version=CRATE_VERSION, crate_sha256=sha(crate), sdk_version=SDK_VERSION,
                  sdk_url=SDK_URL, sdk_sha256=sha(sdk), license_path=license_path,
                  license_sha256=sha(license_bytes), matched_files=matches,
                  scope="Byte comparison of all nine crate SDK files to the official HTTPS package. "
                        "Not a package-signature, actual linkage, or complete license assessment.")
    (args.output / "webview2-sdk-evidence.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(f"PASS: {len(matches)} SDK files matched exact bytes; official license preserved.")


if __name__ == "__main__":
    main()
