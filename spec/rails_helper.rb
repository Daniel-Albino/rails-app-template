# =============================================================================
# spec/rails_helper.rb
# RSpec configuration for Rails. Extra setup lives in spec/support/.
# =============================================================================

require "spec_helper"
ENV["RAILS_ENV"] ||= "test"

require_relative "../config/environment"
abort("Running tests in production!") if Rails.env.production?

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
