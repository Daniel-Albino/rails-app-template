#!/usr/bin/env bash
# =============================================================================
# docker/entrypoints/entrypoint.sh
# Main Rails container entrypoint. Runs every time the container starts.
#
# Database setup is fully idempotent: `rails db:prepare` creates the database
# if it does not exist, loads the schema on first boot, and runs pending
# migrations on subsequent boots. No marker files needed.
#
# Environment knobs:
#   SKIP_DB_PREPARE=true   - skip database preparation (e.g. sidekiq container)
#   DB_WAIT_MAX_ATTEMPTS   - max attempts waiting for PostgreSQL (default: 30)
#   DB_WAIT_SECONDS        - seconds between attempts (default: 2)
#   DB_PREPARE_ATTEMPTS    - db:prepare attempts before giving up (default: 3)
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[OK]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $1"; }

APP_HOME=${APP_HOME:-/app}
cd "${APP_HOME}"

# =============================================================================
# STEP 1 - Gems
# Development (source bind-mounted): install gems added to the Gemfile since the
# image was built. Any other environment: the image must already ship every gem
# (frozen bundle, non-root user), so a missing gem means the image is stale.
# =============================================================================
log_info "Checking gems..."
if ! bundle check > /dev/null 2>&1; then
  if [ "${RAILS_ENV:-development}" = "development" ]; then
    log_warning "Gems missing. Running bundle install..."
    bundle install --jobs="${BUNDLE_JOBS:-4}" --retry="${BUNDLE_RETRY:-3}"
  else
    log_error "Gems missing from the image. Rebuild it (docker compose build)."
    exit 1
  fi
fi
log_success "Gems ready."

# =============================================================================
# STEP 2 - Remove stale server.pid (prevents restart crash)
# =============================================================================
PID_FILE="${APP_HOME}/tmp/pids/server.pid"
if [ -f "${PID_FILE}" ]; then
  log_warning "Stale server.pid found. Removing..."
  rm -f "${PID_FILE}"
fi

# =============================================================================
# STEP 3 - Database preparation (idempotent)
# =============================================================================
wait_for_db() {
  local host="${POSTGRES_HOST:-db}"
  local port="${POSTGRES_PORT:-5432}"
  local user="${POSTGRES_USER:-postgres}"
  local max_attempts="${DB_WAIT_MAX_ATTEMPTS:-30}"
  local wait_seconds="${DB_WAIT_SECONDS:-2}"
  local attempt=0

  # DATABASE_URL (managed databases, PaaS) takes precedence, as in database.yml.
  local target=(-h "${host}" -p "${port}" -U "${user}")
  local label="${host}:${port}"
  if [ -n "${DATABASE_URL:-}" ]; then
    target=(-d "${DATABASE_URL}")
    label="DATABASE_URL"
  fi

  log_info "Waiting for PostgreSQL at ${label}..."
  until pg_isready "${target[@]}" -q; do
    attempt=$((attempt + 1))
    if [ "${attempt}" -ge "${max_attempts}" ]; then
      log_error "PostgreSQL not available after ${max_attempts} attempts. Aborting."
      exit 1
    fi
    sleep "${wait_seconds}"
  done
  log_success "PostgreSQL available."
}

if [ "${SKIP_DB_PREPARE:-false}" != "true" ]; then
  wait_for_db

  # db:prepare does the right thing in every scenario:
  #   - database missing        -> create + load schema + seed
  #   - schema not loaded       -> load schema
  #   - pending migrations      -> migrate
  #   - everything up to date   -> no-op
  # Several replicas may boot at once. Rails migrations take a PostgreSQL
  # advisory lock, so only one migrates; the others fail with
  # ConcurrentMigrationError, retry, and find nothing left to do.
  log_info "Preparing database (rails db:prepare)..."
  max_prepare="${DB_PREPARE_ATTEMPTS:-3}"
  prepare_attempt=1
  until bundle exec rails db:prepare; do
    if [ "${prepare_attempt}" -ge "${max_prepare}" ]; then
      log_error "Database preparation failed after ${max_prepare} attempts. Check the output above."
      exit 1
    fi
    log_warning "db:prepare failed (attempt ${prepare_attempt}/${max_prepare}). Retrying in 5s..."
    prepare_attempt=$((prepare_attempt + 1))
    sleep 5
  done
  log_success "Database ready."
else
  log_info "SKIP_DB_PREPARE=true - skipping database preparation."
fi

# =============================================================================
# STEP 4 - Development only: remove precompiled assets
# A leftover public/assets/.manifest.json switches Propshaft to its static
# resolver, freezing asset digests at boot and breaking CSS live reload.
# The directory is a regenerable build artifact (gitignored); production
# images bake their own copy during the image build, and this guard never
# runs there (RAILS_ENV check).
# =============================================================================
if [ "${RAILS_ENV:-}" = "development" ] && [ -e "${APP_HOME}/public/assets" ]; then
  log_warning "Precompiled assets found in development. Removing public/assets..."
  rm -rf "${APP_HOME}/public/assets"
  log_success "public/assets removed. Propshaft will use the dynamic resolver."
fi

# =============================================================================
# STEP 5 - Run the container command
# =============================================================================
log_success "Container ready. Starting: $*"
echo ""
exec "$@"
