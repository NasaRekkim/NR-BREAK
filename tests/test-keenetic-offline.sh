#!/bin/sh
set -eu
ROOT="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' 0
mkdir -p "$TMP/stage/keenetic"
printf '2.1.0\n' > "$TMP/stage/VERSION"
printf '#!/bin/sh\nexit 99\n' > "$TMP/stage/keenetic/install.sh"
tar -czf "$TMP/candidate.tar.gz" -C "$TMP/stage" VERSION keenetic
DIGEST="$(sha256sum "$TMP/candidate.tar.gz" | awk '{print $1}')"
sh "$ROOT/keenetic/update.sh" --local "$TMP/candidate.tar.gz" --sha256 "$DIGEST" --verify-only
if sh "$ROOT/keenetic/update.sh" --local "$TMP/candidate.tar.gz" --sha256 "$(printf '%064d' 0)" --verify-only; then
    echo 'Incorrect hash accepted' >&2; exit 1
fi
if sh "$ROOT/keenetic/update.sh" --verify-only; then
    echo 'Missing independent digest accepted' >&2; exit 1
fi
echo 'PASS: offline package accepted with exact digest; invalid and missing hashes rejected; no device changes.'
