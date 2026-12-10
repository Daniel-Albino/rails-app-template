# =============================================================================
# config/initializers/better_errors.rb
# better_errors only trusts localhost by default. In Docker requests come from
# the bridge network, so allow the same networks as web-console
# (config/environments/development.rb). Its console executes code: never widen
# this to your LAN.
# =============================================================================

if defined?(BetterErrors) && Rails.env.development?
  ENV.fetch("CONSOLE_ALLOWED_NETWORKS", "172.16.0.0/12").split(",").each do |network|
    BetterErrors::Middleware.allow_ip!(network.strip)
  end
end
