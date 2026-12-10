require "active_support/core_ext/integer/time"

Rails.application.configure do
  config.enable_reloading = true
  config.eager_load = false
  config.consider_all_requests_local = true
  config.server_timing = true

  # Cache: toggle with `bin/rails dev:cache`
  if Rails.root.join("tmp/caching-dev.txt").exist?
    config.action_controller.perform_caching = true
    config.action_controller.enable_fragment_cache_logging = true
    config.public_file_server.headers = { "cache-control" => "public, max-age=#{2.days.to_i}" }
    config.cache_store = :memory_store
  else
    config.action_controller.perform_caching = false
    config.cache_store = :null_store
  end

  # Active Record
  config.active_record.migration_error = :page_load
  config.active_record.verbose_query_logs = true
  config.active_record.query_log_tags_enabled = true

  # Active Storage
  config.active_storage.service = :local

  # Mailer - Mailpit
  config.action_mailer.raise_delivery_errors = false
  config.action_mailer.perform_caching = false
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = {
    address: ENV.fetch("MAIL_HOST", "mailpit"),
    port: ENV.fetch("MAIL_PORT", 1025).to_i
  }
  config.action_mailer.default_url_options = {
    host: ENV.fetch("ACTION_MAILER_DEFAULT_URL_HOST", "localhost:3000")
  }
  Rails.application.routes.default_url_options[:host] = ENV.fetch("APP_HOST", "localhost:3000")

  # Logs
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "debug").to_sym
  config.log_tags = [:request_id]
  # Do not log Docker healthcheck requests
  config.silence_healthcheck_path = "/health"

  # Show where jobs are enqueued and redirects are issued from
  config.active_job.verbose_enqueue_logs = true
  config.action_dispatch.verbose_redirect_logs = true

  config.active_support.deprecation = :log
  config.assets.quiet = true
  config.action_view.annotate_rendered_view_with_filenames = true
  config.action_controller.raise_on_missing_callback_actions = true

  # Error consoles (web-console, better_errors) execute code. In Docker the
  # browser reaches the app through the bridge network (e.g. from 172.21.0.1),
  # not from localhost, so that network must be allowed. That is only safe while
  # the app port is published on loopback (APP_BIND, default 127.0.0.1): then
  # nothing but this machine can connect. With APP_BIND=0.0.0.0, LAN clients can
  # arrive through the same gateway or spoof X-Forwarded-For, so the consoles
  # fall back to localhost only (i.e. off in Docker).
  require "ipaddr"
  app_bind_loopback = begin
    IPAddr.new(ENV.fetch("APP_BIND", "127.0.0.1")).loopback?
  rescue IPAddr::InvalidAddressError
    false
  end
  config.x.console_allowed_networks =
    app_bind_loopback ? ENV.fetch("CONSOLE_ALLOWED_NETWORKS", "172.16.0.0/12").split(",").map(&:strip) : []
  config.web_console.permissions = config.x.console_allowed_networks.dup # web-console appends to it

  # N+1 query detection (bullet): warnings in the log and the browser console.
  config.after_initialize do
    Bullet.enable = true
    Bullet.rails_logger = true
    Bullet.console = true
  end

  # Hosts: localhost and 0.0.0.0 are allowed by default. Tunnels (ngrok):
  config.hosts << /.*\.ngrok(-free)?\.(app|dev|io)/
end
