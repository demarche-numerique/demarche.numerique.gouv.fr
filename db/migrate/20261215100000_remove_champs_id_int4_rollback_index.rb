# frozen_string_literal: true

# First step of the champs.id_int4 cleanup: the unique index that kept the
# rollback a rename goes first, concurrently, so the column drop that follows
# holds its lock only for catalog work.
class RemoveChampsIdInt4RollbackIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :champs, name: 'index_champs_on_id_int4_for_rollback',
                          algorithm: :concurrently, if_exists: true
  end

  # The point of no return of the bigint migration: rebuilding this index takes
  # hours on champs, and the rollback it served is no longer wanted.
  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
