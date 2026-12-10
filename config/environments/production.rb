require "active_support/core_ext/integer/time"

Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = true
  config.consider_all_requests_local = false
  config.action_controller.perform_caching = true

  # Puma serves the fingerprinted assets baked into the image (nginx proxies them).
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Cache on its own Redis (`redis-cache` service, allkeys-lru): the Sidekiq
  # Redis uses noeviction, so a full cache there would make job pushes fail,
  # and Rails.cache.clear (FLUSHDB) would delete every queued job.
  # Connects lazily, so it is safe during assets:precompile.
  config.cache_store = :redis_cache_store, { url: ENV.fetch("REDIS_CACHE_URL", "redis://localhost:6379/1") }

  # Files go to the `storage_data` volume by default. To use object storage,
  # configure the service in config/storage.yml, add its gem (e.g. aws-sdk-s3)
  # and set ACTIVE_STORAGE_SERVICE (e.g. amazon).
  config.active_storage.service = ENV.fetch("ACTIVE_STORAGE_SERVICE", "local").to_sym

  # TLS is terminated by nginx, which also redirects HTTP to HTTPS.
  # assume_ssl: treat every request as HTTPS (secure cookies, https URLs)
  # whatever X-Forwarded-Proto says. force_ssl: HSTS + secure cookies; with
  # assume_ssl on it never redirects. If you set ASSUME_SSL=false (no nginx in
  # front), force_ssl redirects instead, except /health (container healthcheck).
  config.assume_ssl = ENV.fetch("ASSUME_SSL", "true") == "true"
  config.force_ssl = ENV.fetch("FORCE_SSL", "true") == "true"
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/health" } } }

  # Host header allowlist (DNS rebinding protection). /health is exempt so the
  # Docker healthcheck can call http://localhost:3000/health.
  config.hosts = ENV.fetch("ALLOWED_HOSTS", "yourdomain.com").split(",").map(&:strip)
  config.host_authorization = { exclude: ->(request) { request.path == "/health" } }

  # Logging: tagged, to STDOUT (Docker collects it), one line per request via lograge.
  config.log_tags = [:request_id]
  config.logger = ActiveSupport::TaggedLogging.logger($stdout)
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")
  config.silence_healthcheck_path = "/health"
  config.lograge.enabled = true
  config.active_support.report_deprecations = false

  # Action Cable: comma-separated list, e.g. https://yourdomain.com
  if ENV["ACTION_CABLE_ALLOWED_REQUEST_ORIGINS"].present?
    config.action_cable.allowed_request_origins = ENV["ACTION_CABLE_ALLOWED_REQUEST_ORIGINS"].split(",").map(&:strip)
  end

  config.action_mailer.perform_caching = false
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = {
    address: ENV.fetch("SMTP_HOST", "smtp.sendgrid.net"),
    port: ENV.fetch("SMTP_PORT", 587).to_i,
    domain: ENV.fetch("SMTP_DOMAIN", "yourdomain.com"),
    user_name: ENV.fetch("SMTP_USERNAME", "apikey"),
    password: ENV.fetch("SMTP_PASSWORD", nil),
    authentication: :plain,
    enable_starttls_auto: true
  }
  config.action_mailer.default_url_options = {
    host: ENV.fetch("ACTION_MAILER_DEFAULT_URL_HOST", "yourdomain.com"),
    protocol: "https"
  }
  Rails.application.routes.default_url_options[:host] = ENV.fetch("APP_HOST", "yourdomain.com")
  Rails.application.routes.default_url_options[:protocol] = "https"

  config.i18n.fallbacks = true
  config.active_record.dump_schema_after_migration = false
  config.active_record.attributes_for_inspect = [:id]
end
