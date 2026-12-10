# =============================================================================
# lib/tasks/docker.rake
# Common Docker operation Rake tasks.
# Run with: docker compose run --rm rails rails docker:<task>
# =============================================================================

namespace :docker do
  desc "Clean unused Docker images for this project"
  task clean: :environment do
    puts "== Cleaning old Docker images =="
    system "docker image prune -f --filter label=app=my_app"
  end

  desc "Show current Docker environment info"
  task info: :environment do
    puts "\n== Environment Info ==\n"
    puts "  Rails:      #{Rails.version}"
    puts "  Ruby:       #{RUBY_VERSION}"
    puts "  Environment: #{Rails.env}"
    puts "  DB URL:      #{ENV['DATABASE_URL'] || 'not set'}"
    puts "  Redis URL:   #{ENV['REDIS_URL'] || 'not set'}"
    puts ""
  end

  desc "Check PostgreSQL and Redis connectivity"
  task health: :environment do
    puts "\n== Health Check =="

    # PostgreSQL
    begin
      ActiveRecord::Base.with_connection { |connection| connection.select_value("SELECT 1") }
      puts "  [OK] PostgreSQL - connected"
    rescue StandardError => e
      puts "  [FAIL] PostgreSQL - #{e.message}"
    end

    # Redis
    begin
      Sidekiq.redis { |connection| connection.call("PING") }
      puts "  [OK] Redis - connected"
    rescue StandardError => e
      puts "  [FAIL] Redis - #{e.message}"
    end

    puts ""
  end
end
