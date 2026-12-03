# frozen_string_literal: true

class ReindexJoinableProConnectMigrations < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :pro_connect_migrations, :source_email,
      name: :index_pro_connect_migrations_joinable,
      where: "parent_id IS NULL AND state IN ('renamed', 'granted')",
      algorithm: :concurrently
    remove_index :pro_connect_migrations, :source_email,
      name: :index_pro_connect_migrations_on_source_email,
      where: "state = 'renamed'",
      algorithm: :concurrently
  end
end
