# frozen_string_literal: true

# Mark existing migrations as safe
StrongMigrations.start_after = 20220315125851

# Set timeouts for migrations
# If you use PgBouncer in transaction mode, delete these lines and set timeouts on the database user
StrongMigrations.lock_timeout = 10.seconds
StrongMigrations.statement_timeout = 1.hour

# Losing the race for a lock used to fail the whole deploy. Replaying the DDL
# transaction turns transient contention into a slower migration instead.
StrongMigrations.lock_timeout_retries = 30
StrongMigrations.lock_timeout_retry_delay = 5

# Analyze tables after indexes are added
# Outdated statistics can sometimes hurt performance
StrongMigrations.auto_analyze = true

# Remove an invalid index left by a failed concurrent build when the migration runs again
StrongMigrations.remove_invalid_indexes = true

# Set the version of the production database
# so the right checks are run in development
# StrongMigrations.target_version = 10

# Add custom checks
# StrongMigrations.add_check do |method, args|
#   if method == :add_index && args[0].to_s == "users"
#     stop! "No more indexes on the users table"
#   end
# end

# Make some operations safe by default
# See https://github.com/ankane/strong_migrations#safe-by-default
# StrongMigrations.safe_by_default = true
