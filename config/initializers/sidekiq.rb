# =============================================================================
# config/initializers/sidekiq.rb
# Sidekiq 8 configuration for background jobs.
# Sidekiq talks to Redis through redis-client (not the redis gem).
# Since Sidekiq 8.1.8, `config.redis=` raises if the pool already exists:
# keep it inside configure_server / configure_client.
# =============================================================================

Sidekiq.configure_server do |config|
  config.redis = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }
end

Sidekiq.configure_client do |config|
  config.redis = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }
end
