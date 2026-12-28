#!/bin/bash
# Add a WireGuard client and print its config (copy it to the device; scan or import).
# Usage: sudo wg-add-client <name> [endpoint-host-or-ip]
# The client private key is printed once and is not stored on the server.
set -euo pipefail
umask 077

WG_DIR=/etc/wireguard
CONF="${WG_DIR}/wg0.conf"
PORT=51820
SUBNET_PREFIX="10.8.0"

name="${1:-}"
if ! [[ "${name}" =~ ^[A-Za-z0-9_-]{1,32}$ ]]; then
  echo "usage: wg-add-client <name> [endpoint]   (name: letters, digits, _ or -, max 32)" >&2
  exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
  echo "run as root (sudo)" >&2
  exit 1
fi

if grep -q "^# client: ${name}\$" "${CONF}"; then
  echo "client '${name}' already exists" >&2
  exit 1
fi

endpoint="${2:-$(curl -4 -fsS --max-time 10 https://checkip.amazonaws.com | tr -d '[:space:]')}"
if [ -z "${endpoint}" ]; then
  echo "could not determine endpoint; pass it as the second argument" >&2
  exit 1
fi

# next free host address in 10.8.0.2 - 10.8.0.254
used="$(grep -oE "${SUBNET_PREFIX}\.[0-9]+/32" "${CONF}" | cut -d/ -f1 | cut -d. -f4 | sort -n || true)"
host=""
for n in $(seq 2 254); do
  if ! echo "${used}" | grep -qx "${n}"; then host="${n}"; break; fi
done
if [ -z "${host}" ]; then
  echo "no free addresses left in ${SUBNET_PREFIX}.0/24" >&2
  exit 1
fi

client_key="$(wg genkey)"
client_pub="$(echo "${client_key}" | wg pubkey)"
psk="$(wg genpsk)"
server_pub="$(cat "${WG_DIR}/server.pub")"

cat >> "${CONF}" <<PEER

# client: ${name}
[Peer]
PublicKey = ${client_pub}
PresharedKey = ${psk}
AllowedIPs = ${SUBNET_PREFIX}.${host}/32
PEER

# apply without dropping existing sessions
wg syncconf wg0 <(wg-quick strip wg0)

cat <<CLIENT
# ---- client config for '${name}' (save as ${name}.conf) ----
[Interface]
PrivateKey = ${client_key}
Address = ${SUBNET_PREFIX}.${host}/32
DNS = 1.1.1.1

[Peer]
PublicKey = ${server_pub}
PresharedKey = ${psk}
Endpoint = ${endpoint}:${PORT}
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25
CLIENT
