#!/usr/bin/env bash
# =============================================================================
# docker/scripts/generate-self-signed-cert.sh
# Creates a self-signed certificate so nginx can boot before real certificates
# exist (first deploy, local production test). Browsers will warn about it.
#
# Usage:
#   bash docker/scripts/generate-self-signed-cert.sh [domain]
# =============================================================================

set -euo pipefail

DOMAIN="${1:-localhost}"
CERT_DIR="$(cd "$(dirname "$0")/../nginx/certs" && pwd)"

if [ -f "${CERT_DIR}/fullchain.pem" ]; then
  echo "Certificate already exists in ${CERT_DIR}. Delete it first to regenerate."
  exit 0
fi

openssl req -x509 -nodes -newkey rsa:2048 -days 30 \
  -keyout "${CERT_DIR}/privkey.pem" \
  -out "${CERT_DIR}/fullchain.pem" \
  -subj "/CN=${DOMAIN}" \
  -addext "subjectAltName=DNS:${DOMAIN}"

chmod 600 "${CERT_DIR}/privkey.pem"
echo "Self-signed certificate for ${DOMAIN} written to ${CERT_DIR} (valid 30 days)."
