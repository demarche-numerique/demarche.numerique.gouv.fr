# frozen_string_literal: true

class AddPinnedAPITokenIdsToProConnectMigrations < ActiveRecord::Migration[8.1]
  def change
    add_column :pro_connect_migrations, :pinned_api_token_ids, :uuid, array: true, default: [], null: false
  end
end
