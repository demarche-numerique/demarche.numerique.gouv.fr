# frozen_string_literal: true

module InstructeurExportBannerConcern
  extend ActiveSupport::Concern

  included do
    belongs_to :export_banner_requested_export, class_name: 'Export', optional: true
  end

  def export_for_banner(pro_connect:)
    groupe_instructeur_ids = banner_groupe_instructeur_ids(pro_connect:)
    return if groupe_instructeur_ids.empty?

    # What I asked for wins until I close it, and only its banner polls while running.
    requested_export_for_banner(groupe_instructeur_ids) || latest_export_for_banner(groupe_instructeur_ids)
  end

  def request_export!(export)
    update_columns(export_banner_requested_export_id: export.id, export_banner_requested_export_muted: false)
  end

  # Closing hides everything existing now. The requested export is only touched when it is the one
  # the banner showed (not from a stale tab), and closing it while it runs only mutes it: how it ends is still news.
  def dismiss_export_banner!(export_id)
    attributes = { export_banner_dismissed_at: Time.current }
    if export_id == export_banner_requested_export_id
      running = export_banner_requested_export&.pending? || false
      attributes[:export_banner_requested_export_muted] = running
      attributes[:export_banner_requested_export_id] = nil if !running
    end
    update_columns(attributes)
  end

  private

  def banner_groupe_instructeur_ids(pro_connect:)
    procedures = pro_connect ? Procedure.all : Procedure.pro_connect_restriction_none
    assign_to
      .where(manager: [false, nil])
      .where(groupe_instructeur: GroupeInstructeur.where(procedure: procedures))
      .pluck(:groupe_instructeur_id)
  end

  def requested_export_for_banner(groupe_instructeur_ids)
    return if export_banner_requested_export_id.nil?

    export = Export.for_groupe_instructeurs(groupe_instructeur_ids).find_by(id: export_banner_requested_export_id)
    return if export.nil? || (export.generated? && !export.available?) # generated without its file: nothing to offer

    export if !export_banner_requested_export_muted || export.failed? || export.available?
  end

  # Most recent export of my teams ready since the last dismissal, mine or a colleague's.
  # Failures are not dated: automatic retries move updated_at, a failure is only shown as the requested export.
  def latest_export_for_banner(groupe_instructeur_ids)
    export = Export.for_groupe_instructeurs(groupe_instructeur_ids)
      .where(user_profile_type: 'Instructeur')
      .generated
      .where(id: Export.joins(:file_attachment).select(:id)) # a file-less export must not hide an older ready one
      .where(Export.arel_table[:updated_at].gt(export_banner_dismissed_at))
      .order(updated_at: :desc, id: :desc)
      .first
    export if export&.available?
  end
end
