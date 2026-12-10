#!/usr/bin/env bash
# =============================================================================
# docker/scripts/deploy.sh
# Production deploy script via Docker Compose.
#
# Usage:
#   bash docker/scripts/deploy.sh
#   bash docker/scripts/deploy.sh --skip-backup
# =============================================================================

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

log()  { echo -e "${BLUE}[DEPLOY]${NC} $1"; }
ok()   { echo -e "${GREEN}[DEPLOY]${NC} $1"; }
warn() { echo -e "${YELLOW}[DEPLOY]${NC} $1"; }
err()  { echo -e "${RED}[DEPLOY]${NC} $1"; exit 1; }

COMPOSE_FILES=(-f docker-compose.yml -f docker-compose.prod.yml)
SKIP_BACKUP=false

# Parse arguments
for arg in "$@"; do
  case $arg in
    --skip-backup) SKIP_BACKUP=true ;;
  esac
done

echo ""
echo -e "${BOLD}============================================================${NC}"
echo -e "${BOLD}  Deploy my_app -> Production${NC}"
echo -e "${BOLD}============================================================${NC}"
echo ""

# Check that .env exists and load it (compose reads it too, but this script
# needs the values for the checks and the backup below).
[ -f ".env" ] || err ".env file not found. Create it from .env.example."
set -a
# shellcheck disable=SC1091
source .env
set +a

# Check required variables
for var in SECRET_KEY_BASE POSTGRES_USER POSTGRES_PASSWORD REDIS_PASSWORD ALLOWED_HOSTS; do
  [ -n "${!var:-}" ] || err "${var} is not set in .env"
done

# Reject the placeholder values from .env.example: a publicly known
# SECRET_KEY_BASE lets anyone forge sessions and signed cookies.
[ "${#SECRET_KEY_BASE}" -ge 64 ] || err "SECRET_KEY_BASE is too short. Generate one with: openssl rand -hex 64"
case "${SECRET_KEY_BASE}" in *your_secret*) err "SECRET_KEY_BASE still has the .env.example placeholder" ;; esac
for var in POSTGRES_PASSWORD REDIS_PASSWORD; do
  case "${!var}" in
    password|postgres|change_me|*your_*) err "${var} still has a placeholder value. Use: openssl rand -hex 32" ;;
  esac
done
case "${ALLOWED_HOSTS}" in *yourdomain.com*) err "ALLOWED_HOSTS still contains yourdomain.com" ;; esac

# nginx refuses to start without a certificate
[ -f "docker/nginx/certs/fullchain.pem" ] || err "No TLS certificate in docker/nginx/certs. First boot: bash docker/scripts/generate-self-signed-cert.sh yourdomain.com (then docker/scripts/letsencrypt.sh issue ...)"

# Step 1: Database backup
if [ "$SKIP_BACKUP" = false ]; then
  log "STEP 1/6 - Database backup..."
  mkdir -p tmp
  BACKUP_FILE="tmp/db_backup_$(date +%Y%m%d_%H%M%S).sql"
  if docker compose "${COMPOSE_FILES[@]}" exec -T db \
       pg_dump -U "${POSTGRES_USER}" "${POSTGRES_DB:-my_app_production}" > "$BACKUP_FILE" 2>/dev/null; then
    ok "Backup saved to: $BACKUP_FILE"
  else
    rm -f "$BACKUP_FILE"
    warn "Backup failed (expected on the first deploy, when the db is not running yet)"
  fi
else
  warn "STEP 1/6 - Backup skipped (--skip-backup)"
fi

# Step 2: Pull latest base images
log "STEP 2/6 - Pulling base images..."
docker compose "${COMPOSE_FILES[@]}" pull db redis 2>/dev/null || true
ok "Base images updated."

# Step 3: Build new image
log "STEP 3/6 - Building production image..."
docker compose "${COMPOSE_FILES[@]}" build --no-cache rails
ok "Image built."

# Step 4: Run migrations
log "STEP 4/6 - Running migrations..."
# One-off container, before the new code serves traffic. db:prepare also
# creates the database on the first deploy. The entrypoint's own db:prepare is
# skipped here; in the restarted containers it then finds nothing to do.
docker compose "${COMPOSE_FILES[@]}" run --rm -e SKIP_DB_PREPARE=true rails bin/rails db:prepare
ok "Migrations applied."

# Step 5: Restart services
log "STEP 5/6 - Restarting services..."
docker compose "${COMPOSE_FILES[@]}" up -d --remove-orphans
ok "Services restarted."

# Step 6: Health check (nginx answers /health over plain HTTP; Rails may need
# a few seconds to boot, so retry for up to ~60s)
log "STEP 6/6 - Running health check..."
HTTP_STATUS="000"
for _ in $(seq 1 12); do
  HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" http://localhost/health 2>/dev/null || true)
  [ "$HTTP_STATUS" = "200" ] && break
  sleep 5
done

if [ "$HTTP_STATUS" = "200" ]; then
  ok "Health check passed (HTTP $HTTP_STATUS)."
else
  err "Health check failed (HTTP $HTTP_STATUS). Check logs: docker compose logs rails"
fi

echo ""
echo -e "${GREEN}${BOLD}  Deploy completed successfully!${NC}"
echo ""
docker compose "${COMPOSE_FILES[@]}" ps
echo ""
