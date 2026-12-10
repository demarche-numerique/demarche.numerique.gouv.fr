# frozen_string_literal: true

# The swap recreated geo_areas' foreign key NOT VALID so the catalog work could
# stay sub-second. Proving it takes a SHARE UPDATE EXCLUSIVE on geo_areas only,
# so writes keep flowing -- hence its own migration, outside the transaction.
class ValidateChampsGeoAreasForeignKey < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    validate_foreign_key :geo_areas, :champs
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
