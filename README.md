# Rails app template

[![CI](https://github.com/Daniel-Albino/rails-app-template/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Daniel-Albino/rails-app-template/actions/workflows/ci.yml)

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
git clone https://github.com/Daniel-Albino/rails-app-template.git my_app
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
better_errors / web-console error consoles work from your browser in Docker
while the app is published on loopback; with `APP_BIND=0.0.0.0` they are
disabled, because they run code.

On Linux, if your user is not 1000/1000 (`id -u`, `id -g`), set `UID` and
`GID` in `.env` so files the container creates are owned by you.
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
docker compose run --rm rails bin/ci                    # the Ruby checks GitHub CI runs (config/ci.rb; not the Docker job)
docker compose run --rm -e SKIP_DB_PREPARE=true rails bundle exec rspec   # always runs in RAILS_ENV=test
docker compose run --rm -e SKIP_DB_PREPARE=true rails bin/rubocop
docker compose run --rm -e SKIP_DB_PREPARE=true rails bin/brakeman
docker compose run --rm -e SKIP_DB_PREPARE=true rails bin/bundler-audit
```

Tests run inside a transaction that is rolled back after each example
(`use_transactional_fixtures`), system specs included. `spec/rails_helper.rb`
forces `RAILS_ENV=test` and refuses to run unless the database name ends in
`_test` (a `DATABASE_URL` would otherwise point the specs at your dev data).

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
the running container so you can try the gem immediately. Until you rebuild,
the development entrypoint reinstalls missing gems on every container start
(slow); the rebuild bakes them in. In production a missing gem stops the
container with "rebuild the image". Layer caching keeps the rebuild fast
unless `Gemfile.lock` changed.

### System packages (vim, htop, ...)

Everything the container needs lives in the image — nothing is installed at
runtime. Add packages to the `apt-get install` list in the Dockerfile:

- `development` stage → dev-only tools (vim, git, less and zsh are already there)
- `base` stage → runtime libraries needed in production too

Then rebuild: `docker compose build`.

## Local Development (without Docker)

Requires Ruby (see `.ruby-version`), PostgreSQL, and Redis running locally.
`.env.example` uses the Docker hostnames, so point them at your machine in
`.env` first:

```bash
cp .env.example .env
# then in .env:
#   POSTGRES_HOST=localhost
#   REDIS_URL=redis://localhost:6379/0
#   MAIL_HOST=localhost        # Mailpit (or your SMTP server)
bin/setup
bin/dev   # web + sidekiq via overmind/foreman, on 127.0.0.1:3000
```

## Production Compose

Build and run:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml build
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d
```

The production stack is its own compose project (`my_app_prod`), so trying it
locally never touches the development containers or volumes.

Migrations run automatically at boot via the entrypoint (`db:prepare`).
The production image is minimal: production-only gems, precompiled assets
and bootsnap cache, non-root user (uid 1000), jemalloc enabled.

What the production override changes (check the merged result with
`docker compose -f docker-compose.yml -f docker-compose.prod.yml config`):

- No source bind mount: the code baked into the image runs.
- PostgreSQL and Redis publish no ports on the host; Rails only on `127.0.0.1`.
- nginx terminates TLS on 80/443 and proxies to Rails.
- Redis requires a password (`REDIS_PASSWORD`). Two instances: `redis`
  (Sidekiq, Action Cable; `noeviction`, persisted) and `redis-cache`
  (`Rails.cache`; `allkeys-lru`, not persisted), so a full cache can never
  block job pushes and `Rails.cache.clear` can never delete queued jobs.
- Uploads (Active Storage `:local`) persist in the `storage_data` volume.
- Every service rotates its logs (10 MB x 3); nginx logs to `docker compose logs nginx`.

nginx needs a certificate in `docker/nginx/certs/` (`fullchain.pem` +
`privkey.pem`, never committed). Start with a self-signed one, then switch to
Let's Encrypt once DNS points at the server (ports 80/443 open):

```bash
bash docker/scripts/generate-self-signed-cert.sh yourdomain.com
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d
bash docker/scripts/letsencrypt.sh issue yourdomain.com you@example.com   # add --staging to test
bash docker/scripts/letsencrypt.sh renew                                   # daily cron
```

Values in `.env` override the defaults in `docker/environments/production.env`.

Required production environment variables (`.env`):

```bash
SECRET_KEY_BASE=<openssl rand -hex 64>
POSTGRES_USER=<secure_user>
POSTGRES_PASSWORD=<strong_password>
POSTGRES_DB=my_app_production
REDIS_PASSWORD=<redis_password>
ALLOWED_HOSTS=yourdomain.com,www.yourdomain.com
APP_HOST=yourdomain.com
ACTION_MAILER_DEFAULT_URL_HOST=yourdomain.com
SMTP_HOST=smtp.sendgrid.net
SMTP_PASSWORD=<api_key>
SIDEKIQ_USERNAME=<sidekiq_user>
SIDEKIQ_PASSWORD=<sidekiq_password>
```

Optional: `ACTIVE_STORAGE_SERVICE=amazon` (uncomment it in `config/storage.yml`
and `bundle add aws-sdk-s3` first), `ACTION_CABLE_ALLOWED_REQUEST_ORIGINS`,
`ASSUME_SSL` / `FORCE_SSL` (default `true`, TLS terminated by nginx).

`/health` is exempt from host authorization, so the container healthcheck can
call `http://localhost:3000/health`. HTTP to HTTPS redirects are done by nginx.

There is also a guided deploy script (backup, build, migrate, health check):

```bash
bash docker/scripts/deploy.sh              # loads and validates .env (rejects .env.example placeholders)
bash docker/scripts/deploy.sh --skip-backup
```

## CI

GitHub Actions workflow (`.github/workflows/ci.yml`): the checks in `bin/ci`
plus the Docker job.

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

The Ruby version is read from `.ruby-version` everywhere (Gemfile, CI). The
Dockerfile's `FROM ruby:` tag must match it: the Lint job fails otherwise
(e.g. a Dependabot PR that bumps only the Dockerfile; update `.ruby-version`
in the same PR).

## Troubleshooting

**Postgres major version upgrade**: data directories are not compatible across
majors. Since PostgreSQL 18 the volume is `postgres18_data` (mounted at
`/var/lib/postgresql`), so an upgrade starts with an empty database and the
old (PostgreSQL 17) `postgres_data` volume is left untouched. To keep old
data, dump it with the old image (`pg_dump`) and restore it after upgrading.
When you no longer need the old volume:

```bash
docker volume rm my_app_postgres_data
```

**Port already in use**: set `APP_PORT`, `POSTGRES_HOST_PORT` or
`REDIS_HOST_PORT` in `.env` (host side only; inside Docker the app still uses
`db:5432` and `redis:6379`). In development everything is published on
`127.0.0.1` (Redis has no password in dev); set `APP_BIND=0.0.0.0` to expose
the app to your LAN.

**Threads and DB connections**: Puma runs `RAILS_MAX_THREADS` threads (default
3) and `database.yml` opens up to the same number of connections. The Sidekiq
container sets `RAILS_MAX_THREADS` to `SIDEKIQ_CONCURRENCY` (default 5), so
each job thread gets its own connection.

**Force a full database reset** (development only). PostgreSQL refuses to
drop a database with open connections, so stop the app first:

```bash
docker compose stop rails sidekiq
docker compose run --rm rails rails db:reset_and_seed
docker compose up -d
```

## License

MIT
