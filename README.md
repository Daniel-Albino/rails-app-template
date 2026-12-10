# my_app

Rails 8.1 template with Docker, PostgreSQL, Redis, Sidekiq, and production-ready defaults.
No Node/Yarn required — assets use the native Rails stack (importmap + propshaft).

## Stack

| Component | Version |
|---|---|
| Ruby | 4.0.x (see `.ruby-version`) |
| Rails | 8.1.x |
| PostgreSQL | 18 |
| Redis | 8 |
| Sidekiq | 8.x |
| Puma | 8.x |

## Quick Start

```bash
git clone <repo> my_app
cd my_app
bash scripts/rename_project.sh your_project_name   # also creates .env
docker compose up --build
```

That's it — the entrypoint waits for PostgreSQL and runs `rails db:prepare`,
which is idempotent and does the right thing on every boot:

| State | Action |
|---|---|
| Database missing | Creates it, loads `db/schema.rb`, **runs seeds** |
| Pending migrations | Runs migrations only |
| Everything up to date | No-op |

No marker files, no manual steps. To skip it on a given container (the
sidekiq service already does), set `SKIP_DB_PREPARE=true`.

If you skip the rename, just copy the env file first:

```bash
cp .env.example .env
docker compose up --build
```

App URL: `http://localhost:3000` (published on 127.0.0.1 only; set
`APP_BIND=0.0.0.0` in `.env` to reach it from another device). The
better_errors / web-console error consoles work from your browser in Docker and
only accept the Docker network (`CONSOLE_ALLOWED_NETWORKS`), because they run code.
Health: `http://localhost:3000/health`
Mailpit UI: `http://localhost:8025`
Sidekiq UI: `http://localhost:3000/sidekiq`

## Rename Script

Detects the current project name automatically (works even after previous
renames) and updates all references (`my_app`, `MyApp`, `My App`):

```bash
bash scripts/rename_project.sh new_project_name            # interactive
bash scripts/rename_project.sh new_project_name --yes      # no confirmation
bash scripts/rename_project.sh new_project_name --dry-run  # preview only
```

## Common Commands

Database:

```bash
docker compose run --rm rails rails db:prepare
docker compose run --rm rails rails db:migrate
docker compose run --rm rails rails db:rollback
docker compose run --rm rails rails db:seed
```

Rails CLI:

```bash
docker compose run --rm rails rails console
docker compose run --rm rails rails routes
docker compose run --rm rails rails generate model Article title:string body:text
```

Tests and quality:

```bash
docker compose run --rm rails bin/ci                    # everything GitHub CI runs (config/ci.rb)
docker compose run --rm -e SKIP_DB_PREPARE=true rails bundle exec rspec
docker compose run --rm -e SKIP_DB_PREPARE=true rails bin/rubocop
docker compose run --rm -e SKIP_DB_PREPARE=true rails bin/brakeman
docker compose run --rm -e SKIP_DB_PREPARE=true rails bin/bundler-audit
```

Tests run inside a transaction that is rolled back after each example
(`use_transactional_fixtures`), system specs included.

Logs and shell:

```bash
docker compose logs -f rails
docker compose logs -f sidekiq
docker compose exec rails bash
```

## Adding Dependencies

### JavaScript (importmap — no Node/npm needed)

JS packages are managed with importmap and vendored into `vendor/javascript`:

```bash
docker compose exec rails bin/importmap pin lodash        # add
docker compose exec rails bin/importmap unpin lodash      # remove
docker compose exec rails bin/importmap outdated          # check updates
docker compose exec rails bin/importmap update            # update pins
```

Pins are registered in `config/importmap.rb` and committed with the vendored
file — no build step, no `node_modules`. If you later need real bundling
(React, TypeScript), switch to jsbundling: `bundle add jsbundling-rails` and
`rails javascript:install:esbuild`.

### Ruby gems

```bash
docker compose exec rails bundle add <gem>   # updates Gemfile + Gemfile.lock
docker compose build rails                   # bake the gem into the image
docker compose up -d rails sidekiq
```

Gems live in the image, not in a volume. The `bundle add` above installs into
the running container so you can try the gem immediately, but that layer is
discarded when the container is recreated — the rebuild is what makes it
stick. Layer caching keeps the rebuild fast unless `Gemfile.lock` changed.

### System packages (vim, htop, ...)

Everything the container needs lives in the image — nothing is installed at
runtime. Add packages to the `apt-get install` list in the Dockerfile:

- `development` stage → dev-only tools (vim, git, less and zsh are already there)
- `base` stage → runtime libraries needed in production too

Then rebuild: `docker compose build`.

## Local Development (without Docker)

Requires Ruby (see `.ruby-version`), PostgreSQL, and Redis running locally:

```bash
bin/setup
bin/dev   # web + sidekiq via overmind/foreman (falls back to rails server)
```

## Production Compose

Build and run:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml build
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d
```

Migrations run automatically at boot via the entrypoint (`db:prepare`).
The production image is minimal: production-only gems, precompiled assets
and bootsnap cache, non-root user (uid 1000), jemalloc enabled.

What the production override changes (check the merged result with
`docker compose -f docker-compose.yml -f docker-compose.prod.yml config`):

- No source bind mount: the code baked into the image runs.
- PostgreSQL and Redis publish no ports on the host; Rails only on `127.0.0.1`.
- nginx terminates TLS on 80/443 and proxies to Rails.
- Redis requires a password (`REDIS_PASSWORD`).
- Uploads (Active Storage `:local`) persist in the `storage_data` volume.

nginx needs a certificate in `docker/nginx/certs/` (`fullchain.pem` +
`privkey.pem`, never committed). For a first boot or a local test:

```bash
bash docker/scripts/generate-self-signed-cert.sh yourdomain.com
```

Required production environment variables (`.env`):

```bash
SECRET_KEY_BASE=<openssl rand -hex 64>
POSTGRES_USER=<secure_user>
POSTGRES_PASSWORD=<strong_password>
POSTGRES_DB=my_app_production
REDIS_PASSWORD=<redis_password>
ALLOWED_HOSTS=yourdomain.com,www.yourdomain.com
APP_HOST=yourdomain.com
SMTP_HOST=smtp.sendgrid.net
SMTP_PASSWORD=<api_key>
SIDEKIQ_USERNAME=<sidekiq_user>
SIDEKIQ_PASSWORD=<sidekiq_password>
```

Optional: `ACTIVE_STORAGE_SERVICE=amazon` (uncomment it in `config/storage.yml`
and `bundle add aws-sdk-s3` first), `ACTION_CABLE_ALLOWED_REQUEST_ORIGINS`,
`ASSUME_SSL` / `FORCE_SSL` (default `true`, TLS terminated by nginx).

`/health` is exempt from host authorization and the HTTPS redirect, so the
container healthcheck can call `http://localhost:3000/health`.

There is also a guided deploy script (backup, build, migrate, health check):

```bash
bash docker/scripts/deploy.sh              # loads and validates .env first
bash docker/scripts/deploy.sh --skip-backup
```

## CI

GitHub Actions workflow (`.github/workflows/ci.yml`), the same checks as `bin/ci`:

1. **Security** — Brakeman, bundler-audit, importmap audit
2. **Lint** — RuboCop (rails, performance and rspec plugins), cached
3. **RSpec** — full suite against PostgreSQL 18 + Redis 8
4. **Docker** — hadolint (Dockerfile lint), production image build, Trivy scan
   (fails on fixable HIGH/CRITICAL vulnerabilities in OS packages and gems)

Supply chain:

- Every action is pinned to a full commit SHA (a tag can be moved, a SHA cannot).
- The Ruby base image is pinned by digest, and the build runs `apt-get upgrade`.
- Mailpit and Oh My Zsh are pinned to a version/commit.
- Dependabot (`.github/dependabot.yml`) opens weekly PRs for gems, GitHub
  Actions (SHA + comment), Docker images (digest) and compose images.

The Ruby version is read from `.ruby-version` everywhere (Gemfile, CI); keep
the `FROM ruby:` tag in the Dockerfile in sync.

## Troubleshooting

**Postgres major version upgrade**: data directories are not compatible across
majors. Since PostgreSQL 18 the volume is `postgres18_data` (mounted at
`/var/lib/postgresql`), so an upgrade starts with an empty database and the
old `postgres_data` volume is left untouched. To keep old data, dump it with
the old image (`pg_dump`) and restore it after upgrading. When you no longer
need it:

```bash
docker volume rm my_app_postgres_data
```

**Port already in use**: override `APP_PORT`, `POSTGRES_PORT` or `REDIS_PORT`
in `.env`. In development PostgreSQL, Redis and Mailpit only listen on
`127.0.0.1` (Redis has no password in dev); the app listens on all interfaces.

**Threads and DB connections**: Puma runs `RAILS_MAX_THREADS` threads (default
3) and `database.yml` opens up to the same number of connections. The Sidekiq
container sets `RAILS_MAX_THREADS` to `SIDEKIQ_CONCURRENCY` (default 5), so
each job thread gets its own connection.

**Force a full database reset** (development only):

```bash
docker compose run --rm rails rails db:reset_and_seed
```

## License

MIT
