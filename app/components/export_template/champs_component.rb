# frozen_string_literal: true

class ExportTemplate::ChampsComponent < ApplicationComponent
  attr_reader :export_template, :title

  def initialize(title, export_template, type_de_champs)
    @title = title
    @export_template = export_template
    @type_de_champs = type_de_champs
  end

  def historical_libelle(column)
    historical_exported_column = export_template.exported_columns.find { _1.column == column }
    if historical_exported_column
      historical_exported_column.libelle
    else
      column.label
    end
  end

  # The champs under each header section at the top of the form, in the order
  # of the form. A section without any column is left out.
  def sections
    @type_de_champs
      .reject(&:header_section?)
      .slice_when { |type_de_champ, next_type_de_champ| top_section(type_de_champ) != top_section(next_type_de_champ) }
      .filter_map do |type_de_champs|
        columns = type_de_champs.map { tdc_to_columns(it) }.reject(&:empty?)
        { libelle: top_section(type_de_champs.first)&.libelle, columns: } if columns.present?
      end
  end

  def component_prefix
    title.parameterize
  end

  private

  def top_section(type_de_champ) = type_de_champ.ancestors.find(&:header_section?)

  def tdc_to_columns(type_de_champ)
    prefix = type_de_champ.repetition? ? "Bloc répétable" : nil
    type_de_champ.columns(procedure_id: export_template.procedure.id, prefix:).map do |column|
      ExportedColumn.new(column:,
                         libelle: historical_libelle(column),
                         raw: export_template.exported_columns.find { _1.column == column }&.raw)
    end
  end
end
