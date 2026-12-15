#!/bin/sh
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
INSTALL_DIR="/opt/dpi-bypass"
INIT_SCRIPT="/opt/etc/init.d/S99zz-dpi-bypass"
NDM_HOOK="/opt/etc/ndm/netfilter.d/100-dpi-bypass.sh"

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

if [ ! -f "$BIN_SRC" ]; then
    echo "[ERROR] Binary not found: $BIN_SRC"
    exit 1
fi

WAN_IF="$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' | head -n 1)"
if [ -z "$WAN_IF" ]; then
    WAN_IF="eth3"
    echo "[WARN] Could not auto-detect WAN interface, defaulting to $WAN_IF"
else
    echo "[INFO] Detected WAN interface: $WAN_IF"
fi

mkdir -p "$INSTALL_DIR/bin" "$INSTALL_DIR/lua" "$INSTALL_DIR/files/fake" "$INSTALL_DIR/lists" "$INSTALL_DIR/logs"
mkdir -p /opt/etc/init.d /opt/etc/ndm/netfilter.d

cp -f "$BIN_SRC" "$INSTALL_DIR/bin/nfqws2"
chmod +x "$INSTALL_DIR/bin/nfqws2"
cp -f "$REPO_DIR"/lua/*.lua "$INSTALL_DIR/lua/"
cp -f "$REPO_DIR"/files/fake/* "$INSTALL_DIR/files/fake/"
cp -f "$REPO_DIR"/lists/*.txt "$INSTALL_DIR/lists/"
if [ -f "$REPO_DIR/config/profile.args" ]; then
    grep -v '^--wf-' "$REPO_DIR/config/profile.args" | sed "s|{{ROOT}}|$INSTALL_DIR|g" > "$INSTALL_DIR/nfqws2.args"
fi
touch "$INSTALL_DIR/lists/user-bypass.txt" "$INSTALL_DIR/lists/user-exclude.txt"
chmod 666 "$INSTALL_DIR/lists/user-bypass.txt" "$INSTALL_DIR/lists/user-exclude.txt"
if [ -f "$SCRIPT_DIR/collect-logs.sh" ]; then
    cp -f "$SCRIPT_DIR/collect-logs.sh" "$INSTALL_DIR/collect-logs.sh"
    chmod +x "$INSTALL_DIR/collect-logs.sh"
fi
if [ -f "$REPO_DIR/VERSION" ]; then
    cp -f "$REPO_DIR/VERSION" "$INSTALL_DIR/VERSION"
fi
touch "$INSTALL_DIR/lists/domains-auto.txt" "$INSTALL_DIR/logs/hostlist-auto.log"
chmod 666 "$INSTALL_DIR/lists/domains-auto.txt" "$INSTALL_DIR/logs/hostlist-auto.log"

cat > "$INIT_SCRIPT" << EOF
#!/bin/sh

PATH=/opt/bin:/opt/sbin:/sbin:/bin:/usr/sbin:/usr/bin
NFQWS2="$INSTALL_DIR/bin/nfqws2"
LUA="$INSTALL_DIR/lua"
FAKE="$INSTALL_DIR/files/fake"
LISTS="$INSTALL_DIR/lists"
QNUM=200
WAN_IF="$WAN_IF"

load_modules() {
    for m in nfnetlink_queue xt_NFQUEUE xt_connbytes xt_multiport; do
        insmod /lib/modules/\$(uname -r)/\${m}.ko 2>/dev/null || true
    done
}

add_firewall() {
    iptables -t mangle -N DPI_BYPASS 2>/dev/null || true
    iptables -t mangle -F DPI_BYPASS 2>/dev/null || true
    iptables -t mangle -A DPI_BYPASS -p tcp -m multiport --dports 80,443,2053,2083,2087,2096,8443 -m connbytes --connbytes 1:12 --connbytes-mode packets --connbytes-dir original -j NFQUEUE --queue-num \$QNUM --queue-bypass
    iptables -t mangle -A DPI_BYPASS -p udp -m multiport --dports 443,19294:19344,50000:65535 -m connbytes --connbytes 1:8 --connbytes-mode packets --connbytes-dir original -j NFQUEUE --queue-num \$QNUM --queue-bypass

    iptables -t mangle -N DPI_BYPASS_IN 2>/dev/null || true
    iptables -t mangle -F DPI_BYPASS_IN 2>/dev/null || true
    iptables -t mangle -A DPI_BYPASS_IN -p tcp -m multiport --sports 80,443,2053,2083,2087,2096,8443 -m connbytes --connbytes 1:8 --connbytes-mode packets --connbytes-dir reply -j NFQUEUE --queue-num \$QNUM --queue-bypass
    iptables -t mangle -A DPI_BYPASS_IN -p udp -m multiport --sports 443,19294:19344 -m connbytes --connbytes 1:4 --connbytes-mode packets --connbytes-dir reply -j NFQUEUE --queue-num \$QNUM --queue-bypass

    iptables -t mangle -C POSTROUTING -o \$WAN_IF -j DPI_BYPASS 2>/dev/null || iptables -t mangle -A POSTROUTING -o \$WAN_IF -j DPI_BYPASS
    iptables -t mangle -C PREROUTING -i \$WAN_IF -j DPI_BYPASS_IN 2>/dev/null || iptables -t mangle -A PREROUTING -i \$WAN_IF -j DPI_BYPASS_IN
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
    echo "Starting dpi-bypass (nfqws2)..."
    load_modules
    killall -q nfqws2 2>/dev/null || true
    NFQWS_ARGS=\$(tr '\n' ' ' < "$INSTALL_DIR/nfqws2.args")
    \$NFQWS2 --daemon --qnum=\$QNUM --pidfile=/var/run/nfqws2.pid --user=nobody \$NFQWS_ARGS
    add_firewall
}

stop() {
    echo "Stopping dpi-bypass (nfqws2)..."
    del_firewall
    killall -q nfqws2 2>/dev/null || true
    rm -f /var/run/nfqws2.pid
}

case "\$1" in
    start) start ;;
    stop) stop ;;
    restart) stop; sleep 1; start ;;
    firewall) add_firewall ;;
    *) echo "Usage: \$0 {start|stop|restart|firewall}" ;;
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
echo "[OK] Installed and started on $WAN_IF ($ARCH)"
