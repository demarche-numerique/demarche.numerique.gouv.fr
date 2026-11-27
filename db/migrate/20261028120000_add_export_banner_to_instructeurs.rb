# frozen_string_literal: true

class AddExportBannerToInstructeurs < ActiveRecord::Migration[8.1]
  def change
    add_column :instructeurs, :export_banner_requested_export_id, :bigint
    # The requested export was closed while running: show it again only once it ends.
    add_column :instructeurs, :export_banner_requested_export_muted, :boolean, null: false, default: false
    # Existing instructeurs start as having closed everything at deploy time: exports ready before it are not news.
    # A stable expression in UTC (the app's database time zone): stored once, no table rewrite.
    safety_assured do
      add_column :instructeurs, :export_banner_dismissed_at, :datetime, null: false, default: -> { "(now() AT TIME ZONE 'UTC')" }
    end
  end
end
