# frozen_string_literal: true

# A line of a repetition sheet: a row id and its 1-based position, as the
# dossier lays out its rows.
class ProcedureExportService::RepetitionRow < Data.define(:dossier, :id, :index)
  # the rows of a repetition of any revision, empty when the dossier revision
  # does not have it as a repetition
  def self.row_ids(dossier, type_de_champ)
    repetition = dossier.champ_layout.champ(type_de_champ.public_id(nil))
    repetition&.repetition? ? repetition.row_ids : []
  end

  def self.for(dossier, type_de_champ)
    row_ids(dossier, type_de_champ).map.with_index(1) { |id, index| new(dossier:, id:, index:) }
  end

  def spreadsheet_columns(type_de_champs, export_template: nil, format:)
    [
      ['Dossier ID', dossier.id.to_s],
      ['Ligne', :index],
    ] + dossier.champ_values_for_export(type_de_champs, row_id: id, export_template:, format:)
  end
end
