# =============================================================================
# spec/rails_helper.rb
# RSpec configuration for Rails. Extra setup lives in spec/support/.
# =============================================================================

require "spec_helper"
# Forced, not `||=`: in Docker the container env already has RAILS_ENV=development,
# which would load the wrong gem group and point the specs at the dev database.
ENV["RAILS_ENV"] = "test"

require_relative "../config/environment"
abort("Running tests in production!") if Rails.env.production?

# DATABASE_URL overrides database.yml in every environment, test included.
# Refuse to run (maintain_test_schema! below purges the schema) unless the
# database really is a test one.
test_database = ActiveRecord::Base.connection_db_config.database.to_s
unless test_database.end_with?("_test")
  abort("Refusing to run specs against #{test_database.inspect}: not a *_test database.")
end

require "rspec/rails"

Rails.root.glob("spec/support/**/*.rb").each { |file| require file }

# Load the schema if it changed and abort if migrations are pending.
begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

RSpec.configure do |config|
  config.fixture_paths = [Rails.root.join("spec/fixtures")]

  # Each example runs inside a transaction that is rolled back at the end.
  # System specs share the same connection with the Puma server thread
  # (Rails >= 5.1), so this also works with JavaScript drivers.
  config.use_transactional_fixtures = true

  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!
end
