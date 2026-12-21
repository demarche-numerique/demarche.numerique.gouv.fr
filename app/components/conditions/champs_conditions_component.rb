# frozen_string_literal: true

class Conditions::ChampsConditionsComponent < Conditions::ConditionsComponent
  def initialize(tdc:, upper_tdcs:, procedure:)
    @tdc, @condition, @source_tdcs = tdc, tdc.condition, upper_tdcs
    @procedure = procedure
    @champ_value_in_condition = procedure.champ_value_in_condition?
  end

  private

  # The list of targets of a public champ holds its chosen one only: the
  # condition-targets-template controller fills it in when it gets used, from
  # the list the editor renders once (TypesDeChampEditor::ConditionTargetsTemplateComponent).
  # The private annotations a flag lets public champs cite keep the whole list.
  def left_operand_tag(targeted_champ, row_index)
    return super if !targets_from_template?

    label = chosen_target_label(targeted_champ)
    valid = !label.nil?
    selected_target = valid ? targeted_champ : empty
    options = [option_tag(t('.select'), empty, selected_target)]
    options << option_tag(label, targeted_champ, selected_target) if valid

    targeted_champ_select(safe_join(options), row_index, valid:,
      data: { controller: 'condition-targets-template', condition_targets_template_stable_id_value: @tdc.stable_id })
  end

  def targets_from_template?
    TypesDeChampEditor::ConditionTargetsTemplateComponent.fills_targets?(@procedure, is_annotation: @tdc.private?)
  end

  # read off the champ it cites alone, not off every champ above
  def chosen_target_label(targeted_champ)
    cited = @source_tdcs.find { targeted_champ.sources == [it.stable_id] }
    label, _source = to_sources([cited].compact).find { |_label, source| source == targeted_champ }
    label
  end

  def logic_conditionnel_button
    html_class = 'fr-btn fr-btn--tertiary fr-btn--sm'

    if @condition.nil?
      submit_tag(
        t('.enable_conditionnel'),
        formaction: add_condition_path,
        class: html_class
      )
    else
      submit_tag(
        t('.disable_conditionnel'),
        formmethod: 'delete',
        formnovalidate: true,
        data: { turbo_confirm: t('.disable_conditionnel_alert') },
        class: html_class
      )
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
