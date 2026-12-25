#!/bin/sh
# NR-BREAK Keenetic Verified Updater with SHA-256 Check and Rollback (v1.4.0+)
set -e

REPO="NasaRekkim/NR-BREAK"
INSTALL_DIR="/opt/dpi-bypass"
INIT_SCRIPT="/opt/etc/init.d/S99zz-dpi-bypass"
TMP_DIR="/opt/tmp/nr-break-update"
BACKUP_DIR="/opt/tmp/nr-break-backup"
FORCE=0

if [ "$1" = "--force" ]; then
    FORCE=1
fi

normalize_ver() {
    printf '%s' "$1" | tr -d ' \r\n' | sed 's/^[vV]//'
}

ver_to_num() {
    v="$(normalize_ver "$1")"
    maj="$(printf '%s' "$v" | awk -F. '{print ($1+0)}')"
    min="$(printf '%s' "$v" | awk -F. '{print ($2+0)}')"
    pat="$(printf '%s' "$v" | awk -F. '{print ($3+0)}')"
    printf '%d' $(( maj * 1000000 + min * 1000 + pat ))
}

LOCAL_VER="0.0.0"
if [ -f "$INSTALL_DIR/VERSION" ]; then
    LOCAL_VER="$(normalize_ver "$(cat "$INSTALL_DIR/VERSION")")"
fi

AUTH_HEADER=""
if [ -n "$GITHUB_TOKEN" ]; then
    AUTH_HEADER="Authorization: Bearer $GITHUB_TOKEN"
fi

echo "[INFO] Local version: $LOCAL_VER"
API_JSON="$(curl -fsSL ${AUTH_HEADER:+-H "$AUTH_HEADER"} -H "User-Agent: nr-break-keenetic-updater" "https://api.github.com/repos/$REPO/releases/latest")" || {
    echo "[ERROR] Failed to query GitHub Releases API."
    exit 1
}

LATEST_TAG="$(printf '%s\n' "$API_JSON" | grep -m1 '"tag_name"' | sed 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')"
LATEST_VER="$(normalize_ver "$LATEST_TAG")"
PKG_URL="$(printf '%s\n' "$API_JSON" | grep '"browser_download_url"' | grep -m1 'keenetic\.tar\.gz' | sed 's/.*"browser_download_url"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')"
SUMS_URL="$(printf '%s\n' "$API_JSON" | grep '"browser_download_url"' | grep -m1 'SHA256SUMS\.txt' | sed 's/.*"browser_download_url"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')"

if [ -z "$LATEST_TAG" ] || [ -z "$PKG_URL" ] || [ -z "$SUMS_URL" ]; then
    echo "[ERROR] Release $LATEST_TAG is missing keenetic.tar.gz or SHA256SUMS.txt."
    exit 1
fi

echo "[INFO] Latest release: $LATEST_TAG (normalized: $LATEST_VER)"
if [ "$FORCE" -ne 1 ] && [ "$(ver_to_num "$LOCAL_VER")" -ge "$(ver_to_num "$LATEST_VER")" ]; then
    echo "[OK] Already up to date ($LOCAL_VER >= $LATEST_VER). Use --force to reinstall."
    exit 0
fi

PKG_NAME="$(basename "$PKG_URL")"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR/stage"

echo "[INFO] Downloading SHA256SUMS.txt and $PKG_NAME (service remains running)..."
curl -fsSL ${AUTH_HEADER:+-H "$AUTH_HEADER"} -H "User-Agent: nr-break-keenetic-updater" "$SUMS_URL" -o "$TMP_DIR/SHA256SUMS.txt"
curl -fsSL ${AUTH_HEADER:+-H "$AUTH_HEADER"} -H "User-Agent: nr-break-keenetic-updater" "$PKG_URL" -o "$TMP_DIR/$PKG_NAME"

EXPECTED_HASH="$(grep "[[:space:]]\*\?${PKG_NAME}\$" "$TMP_DIR/SHA256SUMS.txt" | awk '{print tolower($1)}' | head -n 1)"
if [ -z "$EXPECTED_HASH" ]; then
    echo "[ERROR] No SHA-256 entry for $PKG_NAME in SHA256SUMS.txt."
    rm -rf "$TMP_DIR"
    exit 1
fi

ACTUAL_HASH="$(sha256sum "$TMP_DIR/$PKG_NAME" | awk '{print tolower($1)}')"
if [ "$ACTUAL_HASH" != "$EXPECTED_HASH" ]; then
    echo "[ERROR] SHA-256 mismatch for $PKG_NAME! Expected $EXPECTED_HASH, got $ACTUAL_HASH."
    rm -rf "$TMP_DIR"
    exit 1
fi
echo "[OK] SHA-256 verified: $ACTUAL_HASH"

tar -xzf "$TMP_DIR/$PKG_NAME" -C "$TMP_DIR/stage"
if [ ! -f "$TMP_DIR/stage/keenetic/install.sh" ] || [ ! -f "$TMP_DIR/stage/VERSION" ]; then
    echo "[ERROR] Staged Keenetic package is incomplete."
    rm -rf "$TMP_DIR"
    exit 1
fi

# Backup current installation for transactional rollback
rm -rf "$BACKUP_DIR"
if [ -d "$INSTALL_DIR" ]; then
    mkdir -p "$BACKUP_DIR"
    cp -a "$INSTALL_DIR" "$BACKUP_DIR/dpi-bypass"
fi

rollback() {
    echo "[WARN] Update failed; restoring previous Keenetic installation..."
    if [ -d "$BACKUP_DIR/dpi-bypass" ]; then
        rm -rf "$INSTALL_DIR"
        cp -a "$BACKUP_DIR/dpi-bypass" "$INSTALL_DIR"
        if [ -x "$INIT_SCRIPT" ]; then
            "$INIT_SCRIPT" restart || true
        fi
    fi
    rm -rf "$TMP_DIR" "$BACKUP_DIR"
}

chmod +x "$TMP_DIR"/stage/keenetic/*.sh
if ! "$TMP_DIR/stage/keenetic/install.sh"; then
    rollback
    exit 1
fi

# Restore all user-owned lists from backup if present
for uf in domains-auto.txt user-bypass.txt user-exclude.txt; do
    if [ -f "$BACKUP_DIR/dpi-bypass/lists/$uf" ]; then
        cp -f "$BACKUP_DIR/dpi-bypass/lists/$uf" "$INSTALL_DIR/lists/$uf"
    fi
done

rm -rf "$TMP_DIR" "$BACKUP_DIR"
echo "[OK] Keenetic updated cleanly to $LATEST_TAG"
