# frozen_string_literal: true

class AddSeenDossiersCountToUserSessions < ActiveRecord::Migration[8.1]
  def change
    add_column :user_sessions, :seen_dossiers_count, :integer, default: 0, null: false
  end
end
