# =============================================================================
# Gemfile - Rails 8.1 / Ruby 4.0 tested compatible stack
# =============================================================================

source "https://rubygems.org"

ruby file: ".ruby-version"

# Core
gem "puma", "~> 8.0"
gem "rails", "~> 8.1.4"

# Database
gem "pg", "~> 1.6"

# Cache & background jobs
gem "redis", "~> 6.1"
gem "sidekiq", "~> 8.1"

# Assets & frontend (native Rails 8 stack, no Node required)
gem "importmap-rails"
gem "propshaft"
gem "stimulus-rails"
gem "turbo-rails"

# Authentication
gem "bcrypt", "~> 3.1"

# Utilities
gem "bootsnap", require: false
# json 3.x has breaking changes (duplicate keys rejected, removed APIs): stay on 2.x until verified
gem "json", "~> 2.21"
gem "tzinfo-data", platforms: %i[windows jruby]

# Image processing (ActiveStorage)
gem "image_processing", "~> 2.3"
gem "ruby-vips", ">= 2.2.1", require: false # loaded on demand by image_processing

gem "amazing_print", "~> 3.0"

group :development, :test do
  gem "brakeman", require: false
  gem "bundler-audit", require: false
  gem "debug", platforms: %i[mri windows], require: "debug/prelude"
  gem "dotenv-rails"
  gem "factory_bot_rails"
  gem "faker"
  gem "rspec-rails", "~> 8.0"
  gem "rubocop", require: false
  gem "rubocop-performance", require: false
  gem "rubocop-rails", require: false
  gem "rubocop-rspec", require: false
  gem "rubocop-rspec_rails", require: false
end

group :development do
  gem "better_errors"
  gem "binding_of_caller"
  gem "bullet"
  gem "rack-mini-profiler"
  gem "web-console"
end

group :test do
  gem "capybara"
  gem "selenium-webdriver"
  gem "shoulda-matchers"
end

group :production do
  gem "lograge"
end
