#!/usr/bin/env bash
# =============================================================================
# docker/scripts/letsencrypt.sh
# Issues and renews Let's Encrypt certificates (HTTP-01 webroot challenge)
# through the on-demand `certbot` service, then installs them where nginx reads
# them (docker/nginx/certs) and reloads nginx.
#
# First deploy (nginx needs some certificate to start):
#   bash docker/scripts/generate-self-signed-cert.sh yourdomain.com
#   docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d
#   bash docker/scripts/letsencrypt.sh issue yourdomain.com you@example.com
#
# Renewal (e.g. a daily cron job; certbot only renews when < 30 days remain):
#   bash docker/scripts/letsencrypt.sh renew
#
# Add --staging as the last argument to test against Let's Encrypt staging.
# =============================================================================

set -euo pipefail

COMPOSE=(docker compose -f docker-compose.yml -f docker-compose.prod.yml)

usage() {
  echo "Usage: $0 issue <domain> <email> [--staging] | renew"
  exit 1
}

# Copies the current certificate of <domain> (symlinks in live/ resolved) to
# /certs, the directory nginx mounts as /etc/nginx/certs.
install_cert() {
  local domain="$1"
  "${COMPOSE[@]}" run --rm --entrypoint sh certbot -c "
    cp -L /etc/letsencrypt/live/${domain}/fullchain.pem /certs/fullchain.pem &&
    cp -L /etc/letsencrypt/live/${domain}/privkey.pem /certs/privkey.pem &&
    chmod 644 /certs/fullchain.pem && chmod 600 /certs/privkey.pem"
  "${COMPOSE[@]}" exec nginx nginx -s reload
  echo "Certificate for ${domain} installed and nginx reloaded."
}

case "${1:-}" in
  issue)
    domain="${2:-}"; email="${3:-}"
    [ -n "${domain}" ] && [ -n "${email}" ] || usage
    extra=()
    [ "${4:-}" = "--staging" ] && extra+=(--staging)
    "${COMPOSE[@]}" run --rm certbot certonly --webroot -w /var/www/certbot \
      -d "${domain}" --email "${email}" --agree-tos --non-interactive "${extra[@]}"
    printf '%s\n' "${domain}" > docker/nginx/certs/.domain
    install_cert "${domain}"
    ;;
  renew)
    [ -f docker/nginx/certs/.domain ] || { echo "No certificate issued yet (run: $0 issue ...)"; exit 1; }
    "${COMPOSE[@]}" run --rm certbot renew --webroot -w /var/www/certbot
    install_cert "$(cat docker/nginx/certs/.domain)"
    ;;
  *)
    usage
    ;;
esac
