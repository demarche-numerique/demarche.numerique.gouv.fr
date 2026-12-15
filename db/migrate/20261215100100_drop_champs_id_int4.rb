# frozen_string_literal: true

# Last step of the champs.id int4 -> bigint migration: the rollback column and
# the trigger that mirrored id into it go. Dropping the column takes its CHECK
# constraints with it, and rewrites nothing.
class DropChampsIdInt4 < ActiveRecord::Migration[8.1]
  # Same retry policy as the swap: each attempt holds up champs traffic for 2 s
  # at most, then lets go and pauses; past MAX_ATTEMPTS the deploy fails with
  # nothing changed.
  MAX_ATTEMPTS = 30
  RETRY_DELAY = 5.seconds

  DROP_SQL = <<~SQL.squish
    SET LOCAL lock_timeout = '2s';
    SET LOCAL statement_timeout = '30s';

    LOCK TABLE champs IN ACCESS EXCLUSIVE MODE;

    DROP TRIGGER IF EXISTS champs_mirror_id_int4 ON champs;
    DROP FUNCTION IF EXISTS champs_mirror_id_int4();
    ALTER TABLE champs DROP COLUMN IF EXISTS id_int4;
  SQL

  def up
    attempts = 0
    begin
      safety_assured { connection.transaction(requires_new: true) { execute(DROP_SQL) } }
    rescue ActiveRecord::LockWaitTimeout, ActiveRecord::Deadlocked
      raise if (attempts += 1) >= MAX_ATTEMPTS

      say "Lock not acquired, retrying in #{RETRY_DELAY.to_i} s (#{attempts}/#{MAX_ATTEMPTS})"
      sleep RETRY_DELAY
      retry
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
