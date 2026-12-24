# frozen_string_literal: true

class AddAPITokenIdsToProConnectMigrations < ActiveRecord::Migration[8.1]
  def change
    add_column :pro_connect_migrations, :api_token_ids, :uuid, array: true
  end
end
