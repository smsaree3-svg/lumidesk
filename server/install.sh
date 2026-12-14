#!/usr/bin/env bash
# LumiDesk server installer: RustDesk's open-source ID server (hbbs) and relay (hbbr),
# locked down for an Oracle Cloud Always Free VM (Ubuntu 22.04/24.04 or Oracle Linux, x86 or Arm).
#
# Run as root:  sudo bash install.sh
# Or paste server/cloud-init.yaml into the VM's "Initialization script" box when you create it.
#
# What it does:
#   * downloads rustdesk-server (pinned version, SHA-256 checked) to /opt/lumidesk-server
#   * runs hbbs and hbbr as an unprivileged "lumidesk" user under systemd, with
#     "-k _" so only clients that have this server's key can use it
#   * opens only the ports LumiDesk needs in the VM's own firewall:
#       TCP 21115-21117 and UDP 21116 (SSH 22 stays as it was)
#   * turns on automatic security updates
#   * prints the server's public key (the "Key" LumiDesk and the iPhone app need)
#     to the screen, the serial console and /root/lumidesk-key.txt
set -euo pipefail

VERSION="1.1.16"
SHA_AMD64="0565c41affe6c3f409b0bddfaf5a24ccbf3f64f5f8e3fec250b69a0d5f6bdbcf"
SHA_ARM64="6a4ae3c5ca257a4278ded72fd17eb2ca4eeb0356a5425e63a3e7fcb0ec6c155c"
INSTALL_DIR=/opt/lumidesk-server
DATA_DIR=/var/lib/lumidesk-server
SVC_USER=lumidesk
# Optional: the address clients use (domain or public IP). Detected if empty.
PUBLIC_HOST="${LUMIDESK_HOST:-}"

log() { echo "[lumidesk] $*"; }
[ "$(id -u)" -eq 0 ] || { echo "Run as root: sudo bash $0"; exit 1; }

case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64; SHA="$SHA_AMD64" ;;
  aarch64|arm64) ARCH=arm64v8; SHA="$SHA_ARM64" ;;
  *) echo "Unsupported CPU: $(uname -m)"; exit 1 ;;
esac

if command -v apt-get >/dev/null; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y curl unzip iptables-persistent unattended-upgrades
  dpkg-reconfigure -f noninteractive unattended-upgrades || true
elif command -v dnf >/dev/null; then
  dnf install -y curl unzip dnf-automatic
  systemctl enable --now dnf-automatic-install.timer || true
fi

log "Downloading rustdesk-server $VERSION ($ARCH)"
tmp=$(mktemp -d)
curl -fsSL -o "$tmp/server.zip" \
  "https://github.com/rustdesk/rustdesk-server/releases/download/${VERSION}/rustdesk-server-linux-${ARCH}.zip"
echo "$SHA  $tmp/server.zip" | sha256sum -c -
unzip -q "$tmp/server.zip" -d "$tmp"
install -d -m 755 "$INSTALL_DIR"
install -m 755 "$tmp/$ARCH/hbbs" "$tmp/$ARCH/hbbr" "$tmp/$ARCH/rustdesk-utils" "$INSTALL_DIR/"
rm -rf "$tmp"

id "$SVC_USER" >/dev/null 2>&1 || useradd --system --home "$DATA_DIR" --shell /usr/sbin/nologin "$SVC_USER"
install -d -m 750 -o "$SVC_USER" -g "$SVC_USER" "$DATA_DIR"

if [ -z "$PUBLIC_HOST" ]; then
  PUBLIC_HOST=$(curl -fsS --max-time 10 https://api.ipify.org || true)
fi
RELAY_ARG=""
[ -n "$PUBLIC_HOST" ] && RELAY_ARG="-r ${PUBLIC_HOST}:21117"

write_unit() { # name, exec
  cat > "/etc/systemd/system/$1.service" <<UNIT
[Unit]
Description=LumiDesk $1
After=network-online.target
Wants=network-online.target

[Service]
User=$SVC_USER
Group=$SVC_USER
WorkingDirectory=$DATA_DIR
ExecStart=$2
Restart=always
RestartSec=5
LimitNOFILE=1048576
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ReadWritePaths=$DATA_DIR

[Install]
WantedBy=multi-user.target
UNIT
}
write_unit lumidesk-hbbs "$INSTALL_DIR/hbbs -k _ $RELAY_ARG"
write_unit lumidesk-hbbr "$INSTALL_DIR/hbbr -k _"

# hbbs makes the key pair on first start; start it first, then the relay, which reads the same key
systemctl daemon-reload
systemctl enable --now lumidesk-hbbs
for _ in $(seq 1 30); do [ -s "$DATA_DIR/id_ed25519.pub" ] && break; sleep 1; done
systemctl enable --now lumidesk-hbbr
chmod 600 "$DATA_DIR/id_ed25519"

log "Opening TCP 21115-21117 and UDP 21116 in the VM firewall"
if command -v firewall-cmd >/dev/null && systemctl is-active --quiet firewalld; then
  firewall-cmd --permanent --add-port=21115-21117/tcp --add-port=21116/udp
  firewall-cmd --reload
else
  # Oracle's Ubuntu images end the INPUT chain with a REJECT rule; insert ours before it
  for rule in "-p tcp -m multiport --dports 21115:21117" "-p udp --dport 21116"; do
    # shellcheck disable=SC2086
    if ! iptables -C INPUT $rule -m state --state NEW -j ACCEPT 2>/dev/null; then
      pos=$(iptables -L INPUT --line-numbers -n | awk '$2=="REJECT"{print $1; exit}')
      if [ -n "$pos" ]; then
        iptables -I INPUT "$pos" $rule -m state --state NEW -j ACCEPT
      else
        iptables -A INPUT $rule -m state --state NEW -j ACCEPT
      fi
    fi
  done
  command -v netfilter-persistent >/dev/null && netfilter-persistent save
fi

KEY=$(cat "$DATA_DIR/id_ed25519.pub")
cat > /root/lumidesk-key.txt <<TXT
LumiDesk server
  ID server : ${PUBLIC_HOST:-<this server's public IP>}
  Relay     : ${PUBLIC_HOST:-<this server's public IP>}
  Key       : $KEY
TXT
chmod 600 /root/lumidesk-key.txt
BANNER="===== LUMIDESK READY  server ${PUBLIC_HOST:-?}  key $KEY ====="
echo "$BANNER"
for c in /dev/console /dev/ttyS0 /dev/ttyAMA0; do [ -w "$c" ] && echo "$BANNER" > "$c" 2>/dev/null || true; done
systemctl --no-pager --lines=0 status lumidesk-hbbs lumidesk-hbbr || true
log "Done. The key is also in /root/lumidesk-key.txt"
