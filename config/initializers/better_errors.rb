# =============================================================================
# config/initializers/better_errors.rb
# better_errors only trusts localhost by default. In Docker requests come from
# the bridge network, so allow the same networks as web-console. The decision
# (and why it is off when APP_BIND is not loopback) lives in
# config/environments/development.rb.
# =============================================================================

if defined?(BetterErrors) && Rails.env.development?
  Rails.configuration.x.console_allowed_networks.each do |network|
    BetterErrors::Middleware.allow_ip!(network)
  end
end
