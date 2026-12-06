#!/usr/bin/env bash
# Bootstrap a hardened sing-box VLESS + XTLS-Vision + REALITY server on Ubuntu 24.04 (TCP 443).
# Run as a sudo-capable user on a dedicated Lightsail / VPS instance:
#   bash scripts/install-server.sh
# Optional environment overrides:
#   SING_BOX_VERSION=1.14.7 REALITY_SNI=www.apple.com LISTEN_PORT=443

set -euo pipefail

SING_BOX_VERSION="${SING_BOX_VERSION:-1.14.7}"
REALITY_SNI="${REALITY_SNI:-www.apple.com}"
LISTEN_PORT="${LISTEN_PORT:-443}"
SERVICE_USER="ohio-singbox"

ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
  x86_64|amd64) ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *)
    echo "Unsupported architecture: $ARCH_RAW" >&2
    exit 1
    ;;
esac

echo "[1/6] Installing prerequisites (curl, tar, nftables, ca-certificates)..."
sudo apt-get update -qq
sudo apt-get install -y -qq curl tar nftables ca-certificates >/dev/null

echo "[2/6] Installing official sing-box v${SING_BOX_VERSION} (linux-${ARCH})..."
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
TAR_URL="https://github.com/SagerNet/sing-box/releases/download/v${SING_BOX_VERSION}/sing-box-${SING_BOX_VERSION}-linux-${ARCH}.tar.gz"
curl -fsSL -o "${TMP_DIR}/sing-box.tar.gz" "$TAR_URL"
tar -xzf "${TMP_DIR}/sing-box.tar.gz" -C "$TMP_DIR"
sudo install -m 0755 "${TMP_DIR}/sing-box-${SING_BOX_VERSION}-linux-${ARCH}/sing-box" /usr/local/bin/sing-box
/usr/local/bin/sing-box version | head -n 1

echo "[3/6] Creating dedicated unprivileged user '${SERVICE_USER}'..."
if ! id -u "$SERVICE_USER" >/dev/null 2>&1; then
  sudo useradd --system --no-create-home --shell /usr/sbin/nologin "$SERVICE_USER"
fi
SB_UID="$(id -u "$SERVICE_USER")"

echo "[4/6] Generating Reality keypair, ShortID, and per-device UUIDs..."
if sudo test -f /etc/sing-box/config.json; then
  echo "Existing /etc/sing-box/config.json detected; refusing to overwrite existing keys." >&2
  echo "Back up and remove /etc/sing-box/config.json first if you want a clean reinstall." >&2
  exit 1
fi

KP="$(/usr/local/bin/sing-box generate reality-keypair)"
REALITY_PRIV="$(printf '%s\n' "$KP" | awk '/PrivateKey:/ {print $2}')"
REALITY_PUB="$(printf '%s\n' "$KP" | awk '/PublicKey:/ {print $2}')"
WIN_UUID="$(/usr/local/bin/sing-box generate uuid)"
IPHONE_UUID="$(/usr/local/bin/sing-box generate uuid)"
SHORT_ID="$(/usr/local/bin/sing-box generate rand --hex 8)"

sudo mkdir -p /etc/sing-box
sudo tee /etc/sing-box/config.json >/dev/null <<EOF
{
  "log": {
    "level": "warn",
    "timestamp": true
  },
  "dns": {
    "servers": [
      {
        "type": "udp",
        "tag": "local-dns",
        "server": "1.1.1.1"
      }
    ],
    "final": "local-dns"
  },
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-reality-in",
      "listen": "0.0.0.0",
      "listen_port": ${LISTEN_PORT},
      "users": [
        {
          "name": "windows",
          "uuid": "${WIN_UUID}",
          "flow": "xtls-rprx-vision"
        },
        {
          "name": "iphone",
          "uuid": "${IPHONE_UUID}",
          "flow": "xtls-rprx-vision"
        }
      ],
      "tls": {
        "enabled": true,
        "server_name": "${REALITY_SNI}",
        "reality": {
          "enabled": true,
          "handshake": {
            "server": "${REALITY_SNI}",
            "server_port": 443
          },
          "private_key": "${REALITY_PRIV}",
          "short_id": [
            "${SHORT_ID}"
          ]
        }
      }
    }
  ],
  "outbounds": [
    {
      "type": "direct",
      "tag": "direct"
    }
  ],
  "route": {
    "default_domain_resolver": {
      "server": "local-dns",
      "strategy": "ipv4_only"
    },
    "rules": [
      {
        "action": "resolve",
        "strategy": "ipv4_only"
      },
      {
        "ip_is_private": true,
        "action": "reject"
      },
      {
        "ip_cidr": [
          "0.0.0.0/8",
          "10.0.0.0/8",
          "100.64.0.0/10",
          "127.0.0.0/8",
          "169.254.0.0/16",
          "172.16.0.0/12",
          "192.0.0.0/24",
          "192.0.2.0/24",
          "192.168.0.0/16",
          "198.18.0.0/15",
          "198.51.100.0/24",
          "203.0.113.0/24",
          "224.0.0.0/4",
          "240.0.0.0/4"
        ],
        "action": "reject"
      }
    ],
    "final": "direct"
  }
}
EOF

sudo chown root:"$SERVICE_USER" /etc/sing-box /etc/sing-box/config.json
sudo chmod 0750 /etc/sing-box
sudo chmod 0640 /etc/sing-box/config.json
sudo -u "$SERVICE_USER" /usr/local/bin/sing-box check -c /etc/sing-box/config.json

echo "[5/6] Configuring kernel nftables egress guards (anti-private-IPv4 & metadata)..."
sudo mkdir -p /etc/nftables.d
sudo tee /etc/nftables.d/private-exit-singbox.nft >/dev/null <<EOF
table inet private_exit_filter {
    set non_public_v4 {
        type ipv4_addr
        flags interval
        elements = {
            0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8,
            169.254.0.0/16, 172.16.0.0/12, 192.0.0.0/24, 192.0.2.0/24,
            192.168.0.0/16, 198.18.0.0/15, 198.51.100.0/24,
            203.0.113.0/24, 224.0.0.0/4, 240.0.0.0/4
        }
    }

    chain singbox_egress {
        type filter hook output priority filter; policy accept;
        meta skuid ${SB_UID} ct direction original meta nfproto ipv6 counter reject with icmpv6 port-unreachable
        meta skuid ${SB_UID} ct direction original ip daddr @non_public_v4 counter reject with icmp port-unreachable
    }
}
EOF

if ! sudo grep -q 'private-exit-singbox.nft' /etc/nftables.conf; then
  printf '\ninclude "/etc/nftables.d/private-exit-singbox.nft"\n' | sudo tee -a /etc/nftables.conf >/dev/null
fi
sudo nft -c -f /etc/nftables.conf
sudo systemctl enable --now nftables
sudo nft -f /etc/nftables.conf

echo "[6/6] Installing and starting hardened systemd service..."
sudo tee /etc/systemd/system/sing-box.service >/dev/null <<UNIT
[Unit]
Description=sing-box VLESS Reality Service
After=network-online.target nftables.service
Wants=network-online.target

[Service]
Type=simple
User=${SERVICE_USER}
Group=${SERVICE_USER}
ExecStart=/usr/local/bin/sing-box run -c /etc/sing-box/config.json
Restart=on-failure
RestartSec=5s
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
UNIT

sudo systemctl daemon-reload
sudo systemctl enable --now sing-box.service
sleep 1
systemctl is-active --quiet sing-box.service

PUBLIC_IPV4="$(curl -4 -fsSL --max-time 5 https://checkip.amazonaws.com 2>/dev/null || echo '<YOUR_SERVER_PUBLIC_IPV4>')"

cat <<SUMMARY

================================================================
sing-box VLESS + REALITY is ACTIVE on TCP port ${LISTEN_PORT}.
(Reality private key is stored ONLY in /etc/sing-box/config.json)
================================================================
SERVER_IP          = ${PUBLIC_IPV4}
SERVER_PORT        = ${LISTEN_PORT}
REALITY_SNI        = ${REALITY_SNI}
REALITY_PUBLIC_KEY = ${REALITY_PUB}
REALITY_SHORT_ID   = ${SHORT_ID}
WINDOWS_UUID       = ${WIN_UUID}
IPHONE_UUID        = ${IPHONE_UUID}

iPhone Shadowrocket Import URI:
vless://${IPHONE_UUID}@${PUBLIC_IPV4}:${LISTEN_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SNI}&fp=ios&pbk=${REALITY_PUB}&sid=${SHORT_ID}&type=tcp#private-ohio-exit
================================================================
SUMMARY
