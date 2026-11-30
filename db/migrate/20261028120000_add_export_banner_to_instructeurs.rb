# frozen_string_literal: true

class AddExportBannerToInstructeurs < ActiveRecord::Migration[8.1]
  def change
    add_column :instructeurs, :export_banner_requested_export_id, :bigint
    add_column :instructeurs, :export_banner_requested_export_muted, :boolean, null: false, default: false
    safety_assured do
      add_column :instructeurs, :export_banner_dismissed_at, :datetime, null: false, default: -> { "(now() AT TIME ZONE 'UTC')" }
    end
  end
end
