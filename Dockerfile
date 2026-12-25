# syntax=docker/dockerfile:1
# check=error=true

# =============================================================================
# STAGE 1: base
# Base image shared by development and production.
# Runtime-only system dependencies. No build tools, no Node (importmap stack).
# =============================================================================
# Pinned by digest: Docker Hub rebuilds the same tag when Debian ships security
# fixes, and Dependabot only notices (and opens a PR) when the digest is pinned.
FROM ruby:4.0.10-slim@sha256:ccc3afdcf3fdf474e7faea6b82ee071e5744c1c045bbf126cc9ecd407f8ce0df AS base

ARG APP_HOME=/app

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_BIN=/usr/local/bundle/bin \
    BUNDLE_JOBS=4 \
    BUNDLE_RETRY=3 \
    GEM_HOME=/usr/local/bundle \
    PATH="/usr/local/bundle/bin:$PATH" \
    APP_HOME=${APP_HOME}

WORKDIR ${APP_HOME}

# Runtime dependencies:
#   libpq5             - PostgreSQL client library (pg gem)
#   postgresql-client  - pg_isready used by the entrypoint
#   libvips42          - image_processing / ActiveStorage variants
#   libjemalloc2       - memory allocator (less fragmentation under Puma/Sidekiq)
#   libyaml-0-2        - psych
# `apt-get upgrade` applies Debian security fixes released after the base image
# was built (Trivy fails CI on fixable HIGH/CRITICAL vulnerabilities).
RUN apt-get update -qq && \
    apt-get upgrade -y && \
    apt-get install -y --no-install-recommends \
      curl \
      ca-certificates \
      libpq5 \
      postgresql-client \
      libvips42 \
      libjemalloc2 \
      libyaml-0-2 && \
    rm -rf /var/lib/apt/lists/*

# Use jemalloc for all Ruby processes
ENV LD_PRELOAD=libjemalloc.so.2

# =============================================================================
# STAGE 2: build
# Compiles native gems. Never ships in the final images.
# =============================================================================
FROM base AS build

RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      build-essential \
      git \
      libpq-dev \
      libyaml-dev \
      pkg-config && \
    rm -rf /var/lib/apt/lists/*

# =============================================================================
# STAGE 3: dev-gems
# All gem groups (development + test included).
# =============================================================================
FROM build AS dev-gems

COPY .ruby-version Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git

# =============================================================================
# STAGE 4: development
# Development image with hot reload and debugging tools.
# =============================================================================
FROM build AS development

ENV RAILS_ENV=development

# Extra dev tools (not present in production)
RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends \
      git \
      less \
      vim \
      zsh && \
    rm -rf /var/lib/apt/lists/*

# Non-root user matching the host UID/GID so files created via the bind mount
# (e.g. `rails g`, `bundle install`) are owned by you instead of root. Compose
# passes UID/GID from .env (default 1000/1000; check yours with `id -u; id -g`).
# --non-unique: macOS users have GID 20, which already exists in Debian (dialout).
# Home is /home/dev, NOT /app: /app is overmounted by the bind volume at runtime,
# so any dotfiles placed there would be hidden.
ARG UID=1000
ARG GID=1000
RUN groupadd --non-unique --gid "${GID}" dev && \
    useradd --non-unique --uid "${UID}" --gid "${GID}" --home-dir /home/dev --create-home --shell /bin/zsh dev

# Oh My Zsh for a nicer `docker compose exec rails zsh` experience (dev only).
# Pinned to a commit and fetched with git instead of piping a script from the
# master branch into sh. Bump OH_MY_ZSH_COMMIT to update.
ARG OH_MY_ZSH_COMMIT=ee24ce51c7b898718ec5a250ce48f5a88ed01568
# hadolint ignore=SC2016
RUN git init -q /home/dev/.oh-my-zsh && \
    git -C /home/dev/.oh-my-zsh fetch -q --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "${OH_MY_ZSH_COMMIT}" && \
    git -C /home/dev/.oh-my-zsh checkout -q FETCH_HEAD && \
    rm -rf /home/dev/.oh-my-zsh/.git && \
    cp /home/dev/.oh-my-zsh/templates/zshrc.zsh-template /home/dev/.zshrc && \
    echo 'export PATH="/usr/local/bundle/bin:$PATH"' >> /home/dev/.zshrc && \
    ln -sf /app/.irbrc /home/dev/.irbrc && \
    chown -R dev:dev /home/dev

# Gems owned by the dev user (so `bundle add` works in the container), copied in a
# single layer: a `chown -R` afterwards would duplicate the whole gem layer.
COPY --from=dev-gems --chown=${UID}:${GID} /usr/local/bundle /usr/local/bundle

COPY docker/entrypoints/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

COPY --chown=dev:dev . .

USER ${UID}:${GID}

EXPOSE 3000

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["bundle", "exec", "rails", "server", "-b", "0.0.0.0", "-p", "3000"]

# =============================================================================
# STAGE 5: prod-gems
# Production gems only (no development/test groups).
# =============================================================================
FROM build AS prod-gems

ENV BUNDLE_WITHOUT="development test" \
    BUNDLE_DEPLOYMENT=1

COPY .ruby-version Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git

# =============================================================================
# STAGE 6: assets
# Precompile assets without needing real credentials (Rails dummy key).
# =============================================================================
FROM prod-gems AS assets

ENV RAILS_ENV=production

COPY . .

RUN SECRET_KEY_BASE_DUMMY=1 bundle exec rails assets:precompile

# =============================================================================
# STAGE 7: production
# Final production image - minimal, non-root, no build tools.
# =============================================================================
FROM base AS production

ENV RAILS_ENV=production \
    BUNDLE_WITHOUT="development test" \
    BUNDLE_DEPLOYMENT=1

# Non-root user with a fixed UID/GID (Kubernetes runAsNonRoot can verify a
# numeric USER) and a real home directory (Bundler warns when HOME is not writable).
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash

WORKDIR /app

# Gems (production only) and precompiled assets
COPY --from=prod-gems /usr/local/bundle /usr/local/bundle
COPY --from=assets /app/public/assets ./public/assets

COPY . .

COPY docker/entrypoints/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Precompile bootsnap caches (gems + app code) for faster boot.
# -j 1 avoids a QEMU bug in multi-arch builds: https://github.com/rails/bootsnap/issues/495
RUN bundle exec bootsnap precompile -j 1 --gemfile app/ lib/ && \
    mkdir -p tmp/pids log storage && \
    chown -R rails:rails tmp log storage

USER 1000:1000

EXPOSE 3000

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["bundle", "exec", "rails", "server", "-b", "0.0.0.0", "-p", "3000"]
