# frozen_string_literal: true

class ValidateChampsNewId < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Un seul scan prouve les deux invariants du backfill : new_id est renseignée
  # et vaut id. Le conjoint IS NOT NULL est indispensable — un CHECK (new_id = id)
  # seul est satisfait par un NULL, et n'implique rien pour le SET NOT NULL.
  def up
    safety_assured do
      execute "SET statement_timeout = 0"
      execute <<~SQL.squish
        ALTER TABLE champs ADD CONSTRAINT champs_new_id_matches_id
          CHECK (new_id IS NOT NULL AND new_id = id) NOT VALID
      SQL
      execute "ALTER TABLE champs VALIDATE CONSTRAINT champs_new_id_matches_id"
      execute "ALTER TABLE champs ALTER COLUMN new_id SET NOT NULL"
    end
  end

  def down
    safety_assured do
      execute "ALTER TABLE champs ALTER COLUMN new_id DROP NOT NULL"
      execute "ALTER TABLE champs DROP CONSTRAINT champs_new_id_matches_id"
    end
  end
end
