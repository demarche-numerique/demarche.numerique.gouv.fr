# frozen_string_literal: true

class Conditions::ChampsConditionsComponent < Conditions::ConditionsComponent
  def initialize(tdc:, upper_tdcs:, procedure:)
    @tdc, @condition, @source_tdcs = tdc, tdc.condition, upper_tdcs
    @procedure = procedure
    @champ_value_in_condition = procedure.champ_value_in_condition?
  end

  private

  # what the condition of a header section hides, a laid out one
  def section_hint
    return t('.title_only') if !@procedure.section_conditions_enabled?

    if (holder = @tdc.alternate_heading_for)
      t('.alternate_heading', libelle: holder.libelle)
    elsif (alternates = @tdc.alternate_headings).any?
      t('.whole_section_with_alternates', libelles: alternates.map { "« #{it.libelle} »" }.to_sentence)
    else
      t('.whole_section')
    end
  end

  def logic_conditionnel_button
    submit_tag(
      t(enable_label),
      formaction: add_condition_path,
      class: 'fr-btn fr-btn--secondary fr-btn--sm fr-btn--icon-left fr-icon-add-line'
    )
  end

  def far_left_tag(row_number)
    super unless row_number.zero?
  end

  def enable_label
    if @tdc.header_section?
      '.enable_section_conditionnel'
    elsif TypesDeChampEditor::InheritedConditionsComponent.new(type_de_champ: @tdc).render?
      '.enable_own_conditionnel'
    else
      '.enable_conditionnel'
    end
  end

  def add_condition_path
    add_row_admin_procedure_condition_path(@procedure.id, @tdc.stable_id)
  end

  def delete_condition_path(row_index)
    delete_row_admin_procedure_condition_path(@procedure.id, @tdc.stable_id, row_index: row_index)
  end

  def input_id_for(name, row_index)
    "#{@tdc.stable_id}-#{name}-#{row_index}"
  end

  def input_prefix
    'type_de_champ[condition_form]'
  end
end
