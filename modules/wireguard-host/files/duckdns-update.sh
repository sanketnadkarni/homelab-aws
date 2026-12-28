#!/usr/bin/env bash
set -euo pipefail

ENV_FILE="/etc/duckdns.env"
SSM_PARAM_NAME="${SSM_PARAM_NAME:-/vpn/duckdns/token}"
AWS_REGION="${AWS_REGION:-ap-south-1}"

if [[ -r "$ENV_FILE" ]]; then
  # shellcheck disable=SC1091
  source "$ENV_FILE"
fi

: "${DUCKDNS_DOMAIN:?Set duckdns_subdomain in vpn/terraform.tfvars}"

# 1. Fetch DuckDNS token from SSM Parameter Store (SecureString)
TOKEN="$(aws ssm get-parameter \
  --region "$AWS_REGION" \
  --name "$SSM_PARAM_NAME" \
  --with-decryption \
  --query "Parameter.Value" \
  --output text)"

if [[ -z "$TOKEN" || "$TOKEN" == "None" ]]; then
  echo "ERROR: Empty token returned from SSM parameter ${SSM_PARAM_NAME}" >&2
  exit 1
fi

# 2. Fetch EC2 public IPv4 via IMDSv2 (retry briefly on cold boot)
IMDS_TOKEN="$(curl -fsS -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 60")"

PUB_IP=""
for _ in $(seq 1 10); do
  PUB_IP="$(curl -fsS -H "X-aws-ec2-metadata-token: ${IMDS_TOKEN}" \
    "http://169.254.169.254/latest/meta-data/public-ipv4" 2>/dev/null || true)"
  if [[ -n "$PUB_IP" ]]; then
    break
  fi
  sleep 2
done

if [[ -z "$PUB_IP" ]]; then
  echo "ERROR: Could not retrieve public-ipv4 from IMDSv2" >&2
  exit 1
fi

# 3. Update DuckDNS (IPv4 only; do not log the token)
RESP="$(curl -fsS -4 --max-time 15 \
  "https://www.duckdns.org/update?domains=${DUCKDNS_DOMAIN}&token=${TOKEN}&ip=${PUB_IP}")"

echo "DuckDNS update for ${DUCKDNS_DOMAIN} (${PUB_IP}): ${RESP}"
[[ "$RESP" == "OK" ]]