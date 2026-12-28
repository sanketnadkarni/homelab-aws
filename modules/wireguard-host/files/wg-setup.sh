#!/bin/bash
# First-boot WireGuard setup: generate the server key on the host, render wg0.conf
# from the template, and start wg-quick@wg0. Safe to re-run; it never overwrites
# an existing key or config (that would drop all peers).
set -euo pipefail
umask 077

WG_DIR=/etc/wireguard
TEMPLATE=/usr/local/share/wireguard/wg0.conf.tpl

mkdir -p "${WG_DIR}"

if [ ! -f "${WG_DIR}/server.key" ]; then
  wg genkey | tee "${WG_DIR}/server.key" | wg pubkey > "${WG_DIR}/server.pub"
fi

if [ ! -f "${WG_DIR}/wg0.conf" ]; then
  wan_iface="$(ip -4 route show default | awk '{print $5; exit}')"
  server_key="$(cat "${WG_DIR}/server.key")"
  sed -e "s|__SERVER_PRIVATE_KEY__|${server_key}|" \
      -e "s|__WAN_IFACE__|${wan_iface}|g" \
      "${TEMPLATE}" > "${WG_DIR}/wg0.conf"
  chmod 600 "${WG_DIR}/wg0.conf"
fi

systemctl enable --now wg-quick@wg0
echo "WireGuard up. Server public key: $(cat "${WG_DIR}/server.pub")"
