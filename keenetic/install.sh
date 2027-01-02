#!/bin/sh
# NR-BREAK Keenetic (OPKG / Entware) Installer — IPv4 (iptables) only
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
INSTALL_DIR="/opt/dpi-bypass"
INIT_SCRIPT="/opt/etc/init.d/S99zz-dpi-bypass"
NDM_HOOK="/opt/etc/ndm/netfilter.d/100-dpi-bypass.sh"
PID_FILE="/var/run/nr-break-nfqws2.pid"

ARCH="$(uname -m)"
case "$ARCH" in
    mips|mipsel)
        BIN_SRC="$REPO_DIR/bin/linux-mipsel/nfqws2"
        ;;
    aarch64|arm64)
        BIN_SRC="$REPO_DIR/bin/linux-arm64/nfqws2"
        ;;
    *)
        echo "[ERROR] Unsupported architecture: $ARCH"
        exit 1
        ;;
esac

if ! command -v readlink >/dev/null 2>&1 || ! readlink -f "$BIN_SRC" >/dev/null 2>&1; then
    echo "[ERROR] Canonical path resolution is required for safe process management." >&2
    exit 1
fi

if [ ! -f "$BIN_SRC" ]; then
    echo "[ERROR] Binary not found: $BIN_SRC"
    exit 1
fi

WAN_IF="$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' | head -n 1)"
if [ -z "$WAN_IF" ]; then
    echo "[ERROR] Could not auto-detect WAN interface; no changes made." >&2
    exit 1
else
    case "$WAN_IF" in *[!A-Za-z0-9_.:-]*) echo "[ERROR] Invalid WAN interface" >&2; exit 1 ;; esac
    echo "[INFO] Detected WAN interface: $WAN_IF"
fi

if [ -x "$INIT_SCRIPT" ]; then
    "$INIT_SCRIPT" stop || { echo "[ERROR] Existing service could not be stopped." >&2; exit 1; }
fi

mkdir -p "$INSTALL_DIR/bin" "$INSTALL_DIR/lua" "$INSTALL_DIR/files/fake" "$INSTALL_DIR/lists" "$INSTALL_DIR/logs"
mkdir -p /opt/etc/init.d /opt/etc/ndm/netfilter.d

cp -f "$BIN_SRC" "$INSTALL_DIR/bin/nfqws2"
chmod +x "$INSTALL_DIR/bin/nfqws2"
cp -f "$REPO_DIR"/lua/*.lua "$INSTALL_DIR/lua/"
cp -f "$REPO_DIR"/files/fake/* "$INSTALL_DIR/files/fake/"

# Copy managed lists while preserving existing user lists and auto-discovered domains
for f in "$REPO_DIR"/lists/*.txt; do
    base="$(basename "$f")"
    case "$base" in
        user-bypass.txt|user-exclude.txt|domains-auto.txt)
            if [ ! -f "$INSTALL_DIR/lists/$base" ]; then
                cp -f "$f" "$INSTALL_DIR/lists/$base"
            fi
            ;;
        *)
            cp -f "$f" "$INSTALL_DIR/lists/$base"
            ;;
    esac
done

if [ -f "$REPO_DIR/config/profile.args" ]; then
    grep -v '^--wf-' "$REPO_DIR/config/profile.args" | sed "s|{{ROOT}}|$INSTALL_DIR|g" > "$INSTALL_DIR/nfqws2.args"
fi

touch "$INSTALL_DIR/lists/user-bypass.txt" "$INSTALL_DIR/lists/user-exclude.txt" "$INSTALL_DIR/lists/domains-auto.txt" "$INSTALL_DIR/logs/hostlist-auto.log"
chmod 664 "$INSTALL_DIR/lists/user-bypass.txt" "$INSTALL_DIR/lists/user-exclude.txt" "$INSTALL_DIR/lists/domains-auto.txt" "$INSTALL_DIR/logs/hostlist-auto.log"

for helper in collect-logs.sh update.sh uninstall.sh; do
    if [ -f "$SCRIPT_DIR/$helper" ]; then
        cp -f "$SCRIPT_DIR/$helper" "$INSTALL_DIR/$helper"
        chmod +x "$INSTALL_DIR/$helper"
    fi
done

if [ -f "$REPO_DIR/VERSION" ]; then
    cp -f "$REPO_DIR/VERSION" "$INSTALL_DIR/VERSION"
fi

cat > "$INIT_SCRIPT" << EOF
#!/bin/sh

PATH=/opt/bin:/opt/sbin:/sbin:/bin:/usr/sbin:/usr/bin
NFQWS2="$INSTALL_DIR/bin/nfqws2"
PID_FILE="$PID_FILE"
QNUM=200
WAN_IF="$WAN_IF"
TCP_PORTS="80,443,2053,2083,2087,2096,8443,61088"
UDP_PORTS_OUT="443,19294:19344,50000:65535"
UDP_PORTS_IN="443,19294:19344"

load_modules() {
    for m in nfnetlink_queue xt_NFQUEUE xt_connbytes xt_multiport; do
        insmod /lib/modules/\$(uname -r)/\${m}.ko 2>/dev/null || true
    done
}

is_own_running() {
    if [ -f "\$PID_FILE" ]; then
        pid="\$(cat "\$PID_FILE" 2>/dev/null)"
        case "\$pid" in ''|*[!0-9]*|0|1) return 1 ;; esac
        expected="\$(readlink -f "\$NFQWS2" 2>/dev/null)" || return 1
        actual="\$(readlink "/proc/\$pid/exe" 2>/dev/null)" || return 1
        if [ -n "\$expected" ] && [ "\$actual" = "\$expected" ] && kill -0 "\$pid" 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

stop_own_process() {
    if is_own_running; then
        pid="\$(cat "\$PID_FILE")"
        kill "\$pid" 2>/dev/null || true
        sleep 1
        if is_own_running; then
            kill -9 "\$pid" 2>/dev/null || true
            sleep 1
        fi
        if is_own_running; then return 1; fi
    fi
    rm -f "\$PID_FILE"
}

# IPv4 mangle chains (IPv6 is not intercepted on Keenetic)
add_firewall() {
    iptables -t mangle -N DPI_BYPASS 2>/dev/null || true
    iptables -t mangle -F DPI_BYPASS 2>/dev/null || true
    iptables -t mangle -A DPI_BYPASS -p tcp -m multiport --dports \$TCP_PORTS -m connbytes --connbytes 1:12 --connbytes-mode packets --connbytes-dir original -j NFQUEUE --queue-num \$QNUM --queue-bypass || return 1
    iptables -t mangle -A DPI_BYPASS -p udp -m multiport --dports \$UDP_PORTS_OUT -m connbytes --connbytes 1:8 --connbytes-mode packets --connbytes-dir original -j NFQUEUE --queue-num \$QNUM --queue-bypass || return 1

    iptables -t mangle -N DPI_BYPASS_IN 2>/dev/null || true
    iptables -t mangle -F DPI_BYPASS_IN 2>/dev/null || true
    iptables -t mangle -A DPI_BYPASS_IN -p tcp -m multiport --sports \$TCP_PORTS -m connbytes --connbytes 1:8 --connbytes-mode packets --connbytes-dir reply -j NFQUEUE --queue-num \$QNUM --queue-bypass || return 1
    iptables -t mangle -A DPI_BYPASS_IN -p udp -m multiport --sports \$UDP_PORTS_IN -m connbytes --connbytes 1:4 --connbytes-mode packets --connbytes-dir reply -j NFQUEUE --queue-num \$QNUM --queue-bypass || return 1

    iptables -t mangle -C POSTROUTING -o \$WAN_IF -j DPI_BYPASS 2>/dev/null || iptables -t mangle -A POSTROUTING -o \$WAN_IF -j DPI_BYPASS || return 1
    iptables -t mangle -C PREROUTING -i \$WAN_IF -j DPI_BYPASS_IN 2>/dev/null || iptables -t mangle -A PREROUTING -i \$WAN_IF -j DPI_BYPASS_IN || return 1
}

del_firewall() {
    while iptables -t mangle -D POSTROUTING -o \$WAN_IF -j DPI_BYPASS 2>/dev/null; do :; done
    while iptables -t mangle -D PREROUTING -i \$WAN_IF -j DPI_BYPASS_IN 2>/dev/null; do :; done
    iptables -t mangle -F DPI_BYPASS 2>/dev/null || true
    iptables -t mangle -X DPI_BYPASS 2>/dev/null || true
    iptables -t mangle -F DPI_BYPASS_IN 2>/dev/null || true
    iptables -t mangle -X DPI_BYPASS_IN 2>/dev/null || true
}

start() {
    echo "Starting NR-BREAK (nfqws2)..."
    load_modules
    stop_own_process || return 1
    NFQWS_ARGS=\$(tr '\n' ' ' < "$INSTALL_DIR/nfqws2.args")
    \$NFQWS2 --daemon --qnum=\$QNUM --pidfile="\$PID_FILE" --user=nobody \$NFQWS_ARGS || return 1
    sleep 1
    if ! is_own_running; then echo "nfqws2 failed to start" >&2; return 1; fi
    if ! add_firewall; then
        del_firewall
        stop_own_process
        return 1
    fi
}

stop() {
    echo "Stopping NR-BREAK (nfqws2)..."
    stop_own_process || return 1
    del_firewall
}

status() {
    if is_own_running; then
        echo "NR-BREAK (nfqws2) is running (PID \$(cat "\$PID_FILE"))."
        exit 0
    else
        echo "NR-BREAK (nfqws2) is stopped."
        exit 3
    fi
}

case "\$1" in
    start) start ;;
    stop) stop ;;
    restart) stop && sleep 1 && start ;;
    status) status ;;
    firewall) if is_own_running; then add_firewall; fi ;;
    *) echo "Usage: \$0 {start|stop|restart|status|firewall}" ;;
esac
EOF
chmod +x "$INIT_SCRIPT"

cat > "$NDM_HOOK" << EOF
#!/bin/sh
if [ "\$table" = "mangle" ]; then
    $INIT_SCRIPT firewall >/dev/null 2>&1
fi
EOF
chmod +x "$NDM_HOOK"

"$INIT_SCRIPT" restart
echo "[OK] Installed and started on $WAN_IF ($ARCH, IPv4)"
