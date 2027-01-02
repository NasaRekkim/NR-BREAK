#!/bin/sh
# NR-BREAK Keenetic offline update: verify attestation on a trusted workstation,
# transfer the archive, and supply its independently calculated SHA-256.
set -eu

INSTALL_DIR="/opt/dpi-bypass"
INIT_SCRIPT="/opt/etc/init.d/S99zz-dpi-bypass"
NDM_HOOK="/opt/etc/ndm/netfilter.d/100-dpi-bypass.sh"
ARCHIVE=""
EXPECTED=""
FORCE=0
VERIFY_ONLY=0

usage() {
    echo "Usage: $0 --local /path/to/NR-BREAK-vX.Y.Z-keenetic.tar.gz --sha256 HASH [--force] [--verify-only]"
    echo "Verify the GitHub release attestation on a trusted computer first; see README / docs/RELEASE_VALIDATION.md."
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --local) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; ARCHIVE="$2"; shift 2 ;;
        --sha256) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; EXPECTED="$2"; shift 2 ;;
        --force) FORCE=1; shift ;;
        --verify-only) VERIFY_ONLY=1; shift ;;
        --help|-h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done
if [ ! -f "$ARCHIVE" ] || ! printf '%s\n' "$EXPECTED" | grep -Eq '^[0-9a-fA-F]{64}$'; then
    echo "[ERROR] A local archive and an independently obtained 64-digit SHA-256 are required." >&2
    usage >&2
    exit 2
fi
EXPECTED="$(printf '%s' "$EXPECTED" | tr '[:upper:]' '[:lower:]')"
if [ "$VERIFY_ONLY" -eq 1 ]; then
    TMP_ROOT="${TMPDIR:-/tmp}"
else
    TMP_ROOT="/opt/tmp"
    mkdir -p "$TMP_ROOT"
fi
TMP_DIR="$(mktemp -d "$TMP_ROOT/nr-break-update.XXXXXX")"
PRESERVE=0
cleanup() {
    if [ "$PRESERVE" -eq 1 ]; then
        echo "[WARN] Recovery backup retained at $TMP_DIR" >&2
    else
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup 0
trap 'exit 1' HUP INT TERM
mkdir "$TMP_DIR/stage"
cp "$ARCHIVE" "$TMP_DIR/candidate.tar.gz"
ACTUAL="$(sha256sum "$TMP_DIR/candidate.tar.gz" | awk '{print tolower($1)}')"
if [ "$ACTUAL" != "$EXPECTED" ]; then
    echo "[ERROR] SHA-256 mismatch; installation not touched." >&2
    exit 1
fi
# Reject obvious archive traversal before extraction. Authenticity is established
# on the trusted workstation, not by the router hash check alone.
tar -tzf "$TMP_DIR/candidate.tar.gz" > "$TMP_DIR/members"
if ! awk '/^\// || /(^|\/)\.\.(\/|$)/ { bad=1 } END { exit bad }' "$TMP_DIR/members"; then
    echo "[ERROR] Unsafe archive member." >&2
    exit 1
fi
tar -xzf "$TMP_DIR/candidate.tar.gz" -C "$TMP_DIR/stage"
STAGE="$TMP_DIR/stage"
if [ ! -f "$STAGE/keenetic/install.sh" ] || [ ! -f "$STAGE/VERSION" ]; then
    echo "[ERROR] Staged Keenetic package is incomplete." >&2
    exit 1
fi
valid_version() {
    printf '%s\n' "$1" | grep -Eq '^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$'
}
NEW_VER="$(tr -d '\r\n' < "$STAGE/VERSION")"
if ! valid_version "$NEW_VER"; then
    echo "[ERROR] Invalid staged VERSION." >&2
    exit 1
fi
echo "[OK] Local SHA-256 and package structure verified: $NEW_VER"
if [ "$VERIFY_ONLY" -eq 1 ]; then
    echo "[OK] Verification only; no installation or service changes."
    exit 0
fi
LOCAL_VER=0.0.0
if [ -f "$INSTALL_DIR/VERSION" ]; then
    LOCAL_VER="$(tr -d '\r\n' < "$INSTALL_DIR/VERSION")"
    if ! valid_version "$LOCAL_VER"; then
        echo "[ERROR] Invalid installed VERSION; inspect before updating." >&2
        exit 1
    fi
fi
if [ "$FORCE" -ne 1 ] && ! awk -v old="$LOCAL_VER" -v new="$NEW_VER" 'BEGIN {
    split(old,a,"."); split(new,b,".")
    for(i=1;i<=3;i++) {
        if(b[i]+0>a[i]+0) exit 0
        if(b[i]+0<a[i]+0) exit 1
    }
    exit 1
}'; then
    echo "[OK] Already up to date or downgrade refused ($LOCAL_VER >= $NEW_VER). Use --force only deliberately."
    exit 0
fi

BACKUP="$TMP_DIR/backup"
mkdir "$BACKUP"
HAD_INSTALL=0
HAD_INIT=0
HAD_HOOK=0
WAS_RUNNING=0
if [ -d "$INSTALL_DIR" ]; then
    cp -a "$INSTALL_DIR" "$BACKUP/dpi-bypass"
    HAD_INSTALL=1
fi
if [ -f "$INIT_SCRIPT" ]; then
    cp -a "$INIT_SCRIPT" "$BACKUP/init"
    HAD_INIT=1
    if "$INIT_SCRIPT" status >/dev/null 2>&1; then WAS_RUNNING=1; fi
fi
if [ -f "$NDM_HOOK" ]; then
    cp -a "$NDM_HOOK" "$BACKUP/hook"
    HAD_HOOK=1
fi
# Retain the recovery directory until all mutations have succeeded.
PRESERVE=1
rollback() {
    echo "[WARN] Update failed; restoring previous files and service state." >&2
    ok=1
    if [ -x "$INIT_SCRIPT" ]; then "$INIT_SCRIPT" stop || ok=0; fi
    rm -rf "$INSTALL_DIR" || ok=0
    if [ "$HAD_INSTALL" -eq 1 ]; then cp -a "$BACKUP/dpi-bypass" "$INSTALL_DIR" || ok=0; fi
    if [ "$HAD_INIT" -eq 1 ]; then cp -a "$BACKUP/init" "$INIT_SCRIPT" || ok=0; else rm -f "$INIT_SCRIPT" || ok=0; fi
    if [ "$HAD_HOOK" -eq 1 ]; then cp -a "$BACKUP/hook" "$NDM_HOOK" || ok=0; else rm -f "$NDM_HOOK" || ok=0; fi
    if [ "$WAS_RUNNING" -eq 1 ] && [ -x "$INIT_SCRIPT" ]; then "$INIT_SCRIPT" start || ok=0; fi
    if [ "$ok" -eq 1 ]; then PRESERVE=0; else echo "[ERROR] Rollback incomplete; keep the backup." >&2; fi
}

if [ "$WAS_RUNNING" -eq 1 ] && ! "$INIT_SCRIPT" stop; then
    echo "[ERROR] Could not stop previous service; no installation attempted." >&2
    exit 1
fi
if ! chmod +x "$STAGE"/keenetic/*.sh || ! "$STAGE/keenetic/install.sh"; then
    rollback
    exit 1
fi
for user_file in domains-auto.txt user-bypass.txt user-exclude.txt; do
    if [ -f "$BACKUP/dpi-bypass/lists/$user_file" ]; then
        if ! cp -f "$BACKUP/dpi-bypass/lists/$user_file" "$INSTALL_DIR/lists/$user_file"; then
            rollback
            exit 1
        fi
    fi
done
if [ "$WAS_RUNNING" -eq 0 ] && [ "$HAD_INIT" -eq 1 ]; then
    if ! "$INIT_SCRIPT" stop; then rollback; exit 1; fi
fi
PRESERVE=0
echo "[OK] Keenetic updated to $NEW_VER"
