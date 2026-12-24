# frozen_string_literal: true

class AddFollowedDossierIdsToProConnectMigrations < ActiveRecord::Migration[8.1]
  def change
    add_column :pro_connect_migrations, :followed_dossier_ids, :bigint, array: true
  end
end
