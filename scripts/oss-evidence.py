#!/usr/bin/env python3
"""Read-only evidence from declared dependency metadata and GitHub API snapshots."""
import collections
import datetime
import json
import pathlib
import re
import sys


def read(path):
    return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def license_flag(expression):
    if not expression:
        return "missing expression"
    if re.search(r"(?<![A-Za-z])(?:A?GPL|LGPL|MPL|EPL|CDDL|OSL|SSPL|BUSL|LicenseRef|CC-BY-SA)", expression, re.I):
        return "manual review (possible reciprocal or custom terms)"
    return ""


def licenses(all_path, windows_path, npm_path, out):
    all_meta, win_meta, npm = map(read, (all_path, windows_path, npm_path))
    windows_ids = {node["id"] for node in win_meta["resolve"]["nodes"]}
    rows = []
    for package in all_meta["packages"]:
        if package["id"] in all_meta["workspace_members"]:
            continue
        expression = package.get("license")
        rows.append(dict(ecosystem="cargo", name=package["name"], version=package["version"],
                         license=expression, license_file=package.get("license_file"),
                         windows_resolve=package["id"] in windows_ids, review=license_flag(expression)))
    for path, package in npm["packages"].items():
        if not path:
            continue
        expression = package.get("license")
        rows.append(dict(ecosystem="npm", name=path.rsplit("node_modules/", 1)[-1],
                         version=package["version"], license=expression, dev=package.get("dev", False),
                         review=license_flag(expression)))
    rows.sort(key=lambda r: (r["ecosystem"], r["name"], r["version"]))
    write_json(out / "licenses.json", rows)
    counts = collections.Counter((r["ecosystem"], r["license"] or "(missing)") for r in rows)
    lines = ["# Declared dependency licenses", "",
             "All resolved Cargo packages and npm lock entries; Windows Cargo graph marked separately.",
             "Build/dev and optional dependencies may be included. This is not a binary linkage inventory.",
             "Expressions are upstream metadata, not legal clearance; flags are heuristic and require review.", "",
             "| Ecosystem | Declared expression | Entries |", "|---|---|---:|"]
    lines += [f"| {eco} | {expr} | {count} |" for (eco, expr), count in sorted(counts.items())]
    lines += ["", f"Total entries: {len(rows)}.", "",
              f"Cargo Windows-resolved entries: {sum(r.get('windows_resolve', False) for r in rows)}.", "",
              "## Manual-review flags", ""]
    lines += [f"- {r['ecosystem']} {r['name']} {r['version']}: {r['license'] or '(missing)'} — {r['review']}"
              for r in rows if r["review"]]
    report = "\n".join(lines) + "\n"
    (out / "licenses.md").write_text(report, encoding="utf-8")
    print(report)


def metrics(repo_path, releases_path, out):
    repo, pages = read(repo_path), read(releases_path)
    observed = datetime.datetime.now(datetime.timezone.utc).isoformat()
    releases = []
    for page in pages:
        for release in page:
            if release["draft"]:
                continue
            assets = [{k: asset[k] for k in ("name", "download_count", "size")} for asset in release["assets"]]
            releases.append(dict(tag=release["tag_name"], prerelease=release["prerelease"],
                                 published_at=release["published_at"], assets=assets))
    snapshot = {k: repo[k] for k in ("full_name", "created_at", "pushed_at", "stargazers_count", "forks_count", "open_issues_count")}
    snapshot.update(observed_at=observed, releases=releases)
    write_json(out / "metrics.json", snapshot)
    lines = ["# Public repository metrics", "", f"Observed: {observed}",
             f"Stars: {snapshot['stargazers_count']}; forks: {snapshot['forks_count']}; open issues + PRs: {snapshot['open_issues_count']}.",
             "", "| Release | Published | Asset | Downloads |", "|---|---|---|---:|"]
    for release in releases:
        for asset in release["assets"]:
            lines.append(f"| {release['tag']} | {release['published_at']} | {asset['name']} | {asset['download_count']} |")
    lines += ["", "Counts are GitHub release asset requests, not unique users or installs. Repeated downloads, automated upgrade tests and mirror verification can contribute. Source archive downloads are not included. Tor mirror and supporting assets are not NR-BREAK user downloads. No aggregate adoption claim is made."]
    (out / "metrics.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    mode, first, second, *rest = sys.argv[1:]
    if mode == "licenses":
        third, output = rest
        licenses(first, second, third, pathlib.Path(output))
    elif mode == "metrics":
        output, = rest
        metrics(first, second, pathlib.Path(output))
    else:
        raise SystemExit("Expected licenses or metrics")
