# =============================================================================
# config/ci.rb
# Local CI, same checks as GitHub Actions. Run with: bin/ci
# (inside Docker: docker compose run --rm rails bin/ci)
# =============================================================================

CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Style: Ruby", "bin/rubocop"

  step "Security: Gem audit", "bin/bundler-audit check --update"
  step "Security: Importmap vulnerability audit", "bin/importmap audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"

  # Each step is a single shell string: extra arguments are passed as argv (no shell).
  step "Tests: Prepare database", "env RAILS_ENV=test bin/rails db:prepare"
  step "Tests: RSpec", "env RAILS_ENV=test bundle exec rspec"
end
