# =============================================================================
# lib/tasks/db.rake
# Custom Rake tasks for database operations.
# Migration status: use the built-in `bin/rails db:migrate:status`.
# =============================================================================

namespace :db do
  desc "Drop, recreate, migrate, and seed the database (useful in development)"
  task reset_and_seed: :environment do
    puts "== Running full DB reset =="
    Rake::Task["db:drop"].invoke
    Rake::Task["db:create"].invoke
    Rake::Task["db:migrate"].invoke
    Rake::Task["db:seed"].invoke
    puts "== Reset complete! =="
  end
end
