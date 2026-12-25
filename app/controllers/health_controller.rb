# =============================================================================
# app/controllers/health_controller.rb
# Health check endpoint for Docker and load balancers.
# GET /health -> 200 when every check passes, 503 otherwise.
#
# Inherits from ActionController::API: no CSRF, browser or locale filters.
# Host authorization and the SSL redirect exclude /health (production.rb),
# so the container healthcheck can call http://localhost:3000/health.
# =============================================================================

class HealthController < ActionController::API
  def show
    checks = { database: database_healthy?, redis: redis_healthy? }
    healthy = checks.values.all?

    render json: { status: healthy ? "ok" : "error", checks: checks },
           status: healthy ? :ok : :service_unavailable
  end

  private

  def database_healthy?
    ActiveRecord::Base.with_connection { |connection| connection.select_value("SELECT 1") == 1 }
  rescue StandardError
    false
  end

  # Uses Sidekiq's connection pool (the same Redis the jobs depend on) instead
  # of opening a new connection on every probe.
  def redis_healthy?
    Sidekiq.redis { |connection| connection.call("PING") } == "PONG"
  rescue StandardError
    false
  end
end
