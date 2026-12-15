# frozen_string_literal: true

# Fifth step of the champs.id int4 -> bigint migration: new_id becomes the
# primary key and id becomes id_int4, kept only as a rollback path.
#
# Everything the swap needs already exists (indexes, CHECK, NOT NULL), so this
# is pure catalog work and stays sub-second. The short lock_timeout is what
# matters: while an ACCESS EXCLUSIVE request waits, every query on champs queues
# behind it, reads included. Losing the race rolls everything back and tries
# again, here only: no other migration inherits the retries.
class SwapChampsPrimaryKeyToBigint < ActiveRecord::Migration[8.1]
  # Each attempt holds up champs traffic for 2 s per lock at most, then lets go
  # and pauses. 30 attempts ride out about four minutes of contention; past
  # that the deploy fails with nothing changed, to rerun once the blocker is gone.
  MAX_ATTEMPTS = 30
  RETRY_DELAY = 5.seconds

  # The mirror has to be reversed in the same transaction: left in place, it
  # would write into id_int4 under its old name one statement after the rename.
  CREATE_CHAMPS_MIRROR_ID_INT4_TRIGGER = <<~SQL # rubocop:disable Rails/SquishedSQLHeredocs
    CREATE OR REPLACE FUNCTION champs_mirror_id_int4() RETURNS trigger AS $$
    BEGIN
      IF NEW.id <= 2147483647 THEN
        NEW.id_int4 := NEW.id;
      ELSE
        NEW.id_int4 := NULL;
      END IF;
      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;

    DROP TRIGGER IF EXISTS champs_mirror_id_int4 ON champs;

    CREATE TRIGGER champs_mirror_id_int4
      BEFORE INSERT ON champs
      FOR EACH ROW EXECUTE FUNCTION champs_mirror_id_int4();
  SQL

  SWAP_SQL = <<~SQL # rubocop:disable Rails/SquishedSQLHeredocs
    SET LOCAL lock_timeout = '2s';
    SET LOCAL statement_timeout = '30s';

    LOCK TABLE champs, geo_areas IN ACCESS EXCLUSIVE MODE;

    DROP TRIGGER IF EXISTS champs_mirror_new_id ON champs;
    DROP FUNCTION IF EXISTS champs_mirror_new_id();
    ALTER TABLE geo_areas DROP CONSTRAINT fk_rails_01c2a6fc48;
    ALTER TABLE champs DROP CONSTRAINT champs_pkey;

    ALTER TABLE champs RENAME COLUMN id TO id_int4;
    ALTER TABLE champs RENAME COLUMN new_id TO id;
    ALTER TABLE champs ADD CONSTRAINT champs_pkey PRIMARY KEY USING INDEX index_champs_on_new_id;
    ALTER TABLE champs RENAME CONSTRAINT champs_new_id_matches_id TO champs_id_int4_matches_id;

    ALTER SEQUENCE champs_id_seq AS bigint MAXVALUE 9223372036854775807;
    ALTER TABLE champs ALTER COLUMN id_int4 DROP DEFAULT;
    ALTER TABLE champs ALTER COLUMN id_int4 DROP NOT NULL;
    ALTER TABLE champs ALTER COLUMN id SET DEFAULT nextval('champs_id_seq');
    ALTER SEQUENCE champs_id_seq OWNED BY champs.id;

    DROP INDEX index_champs_on_degraded_external_state;
    ALTER INDEX index_champs_on_degraded_external_state_new
      RENAME TO index_champs_on_degraded_external_state;

    #{CREATE_CHAMPS_MIRROR_ID_INT4_TRIGGER}

    ALTER TABLE geo_areas ADD CONSTRAINT fk_rails_01c2a6fc48
      FOREIGN KEY (champ_id) REFERENCES champs(id) NOT VALID;
  SQL

  # The nested transaction restarts the migration's own one on failure, so the
  # swap still commits together with its schema_migrations row.
  def up
    attempts = 0
    begin
      safety_assured { connection.transaction(requires_new: true) { execute(SWAP_SQL) } }
    rescue ActiveRecord::LockWaitTimeout, ActiveRecord::Deadlocked
      raise if (attempts += 1) >= MAX_ATTEMPTS

      say "Lock not acquired, retrying in #{RETRY_DELAY.to_i} s (#{attempts}/#{MAX_ATTEMPTS})"
      sleep RETRY_DELAY
      retry
    end
  end

  # Deliberately irreversible: a reflex db:rollback during an incident is the
  # last thing we want. The way back is the runbook, run by hand.
  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
