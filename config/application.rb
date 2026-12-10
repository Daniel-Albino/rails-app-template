require_relative "boot"
require "rails/all"

Bundler.require(*Rails.groups)

module MyApp
  class Application < Rails::Application
    config.load_defaults 8.1

    # Autoload and eager load lib/ (except folders without Ruby code).
    config.autoload_lib(ignore: %w[assets tasks])

    config.time_zone = "Lisbon"

    config.i18n.default_locale = :en
    config.i18n.available_locales = %i[en]
    config.i18n.load_path += Rails.root.glob("config/locales/**/*.{rb,yml}")

    config.active_job.queue_adapter = :sidekiq
    # deliver_later uses the `mailers` queue from config/sidekiq.yml (default would be "default")
    config.action_mailer.deliver_later_queue_name = :mailers

    # RSpec + FactoryBot, no system test files.
    config.generators do |g|
      g.test_framework :rspec, view_specs: false, helper_specs: false, routing_specs: false
      g.fixture_replacement :factory_bot, dir: "spec/factories"
      g.system_tests nil
    end
  end
end
