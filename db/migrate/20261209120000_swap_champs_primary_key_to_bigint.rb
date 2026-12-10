# frozen_string_literal: true

# Fifth step of the champs.id int4 -> bigint migration: new_id becomes the
# primary key and id becomes id_int4, kept only as a rollback path.
#
# Everything the swap needs already exists (indexes, CHECK, NOT NULL), so this
# is pure catalog work and stays sub-second. The short lock_timeout is what
# matters: while an ACCESS EXCLUSIVE request waits, every query on champs queues
# behind it, reads included. Strong Migrations replays the whole transaction on
# timeout (lock_timeout_retries), so losing the race costs nothing.
class SwapChampsPrimaryKeyToBigint < ActiveRecord::Migration[8.1]
  # The mirror has to be reversed in the same transaction: left in place, it
  # would write into id_int4 under its old name one statement after the rename.
  CREATE_CHAMPS_MIRROR_ID_INT4_TRIGGER = <<~SQL # rubocop:disable Rails/SquishedSQLHeredocs
    CREATE OR REPLACE FUNCTION champs_mirror_id_int4() RETURNS trigger AS $$
    BEGIN
      IF NEW.id <= 2147483647 THEN
        NEW.id_int4 := NEW.id;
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

    DROP TRIGGER champs_mirror_new_id ON champs;
    DROP FUNCTION champs_mirror_new_id();
    ALTER TABLE geo_areas DROP CONSTRAINT fk_rails_01c2a6fc48;
    ALTER TABLE champs DROP CONSTRAINT champs_pkey;

    ALTER TABLE champs RENAME COLUMN id TO id_int4;
    ALTER TABLE champs RENAME COLUMN new_id TO id;
    ALTER TABLE champs ADD CONSTRAINT champs_pkey PRIMARY KEY USING INDEX index_champs_on_new_id;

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

  def up
    safety_assured { execute(SWAP_SQL) }
  end

  # Deliberately irreversible: a reflex db:rollback during an incident is the
  # last thing we want. The way back is the runbook, run by hand.
  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
