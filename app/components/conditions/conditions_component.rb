# frozen_string_literal: true

class Conditions::ConditionsComponent < ApplicationComponent
  include Logic

  # a header section no other one holds: at the top of the form, of the
  # annotations or of a repetition
  def self.top_section?(tdc) = tdc.header_section? && !tdc.parent&.header_section?

  SUPPORTED_TYPES = [:integer, :decimal, :enum, :enums, :boolean].freeze

  # In column mode, the columns of a champ a row may compare
  def self.target_columns(tdc, procedure_id:)
    return [] if tdc.repetition?

    tdc.columns(procedure_id:).filter { it.filterable && it.type.in?(SUPPORTED_TYPES) }
  end

  # Whether a condition may cite a champ: by its value, or in column mode by
  # one of its columns
  def self.source?(tdc, champ_value_mode:, procedure_id:)
    champ_value_mode ? tdc.conditionable? : target_columns(tdc, procedure_id:).present?
  end

  # Whether a champ above may be cited, the first one found telling: building
  # the columns of every champ above every card is what costs.
  def render?
    @condition.present? || @source_tdcs.any? { self.class.source?(it, champ_value_mode: !column_mode?, procedure_id: @procedure.id) }
  end

  private

  def rows
    condition_per_row.map { |c| Logic.split_condition(c) }
  end

  def condition_per_row
    if [And, Or].include?(@condition.class)
      @condition.operands
    else
      [@condition].compact
    end
  end

  def far_left_tag(row_number)
    if row_number == 0
      t('.display_if')
    elsif row_number == 1
      select_tag(
        "#{input_prefix}[top_operator_name]",
        options_for_select(options_for_far_left_tag, @condition.class.name),
        class: 'fr-select'
      )
    end
  end

  def options_for_far_left_tag
    [And, Or]
      .map(&:name)
      .map { |name| [t(name, scope: 'logic.operators'), name] }
  end

  def left_operand_tag(targeted_champ, row_index)
    # current_target can be invalid if
    # - its type has changed : number -> carto
    # - it has been removed
    # - it has been put lower in the form
    current_target_valid = sources_by_visibility
      .values
      .flat_map(&:values)
      .flat_map { it.map(&:last) }
      .include?(targeted_champ)

    selected_target = current_target_valid ? targeted_champ : empty

    targeted_champ_select(target_options_html(selected_target), row_index, valid: current_target_valid)
  end

  def targeted_champ_select(options_html, row_index, valid:, data: nil)
    select_tag(
      input_name_for('targeted_champ'),
      options_html,
      onchange: "this.form.action = this.form.action + '/change_targeted_champ?row_index=#{row_index}'",
      id: input_id_for('targeted_champ', row_index),
      class: { 'fr-select': true, alert: !valid },
      data:
    )
  end

  def target_options_html(selected_target)
    options = [option_tag(t('.select'), empty, selected_target)]
    options += section_options(sources_by_visibility[:public], selected_target)

    if sources_by_visibility[:private].present?
      private_options = safe_join(section_options(sources_by_visibility[:private], selected_target))
      options << content_tag(:optgroup, private_options, label: t('.private_annotations_group'))
    end

    safe_join(options)
  end

  def section_options(sources_by_section, selected_target)
    sources_by_section.flat_map do |section, sources|
      options = sources.map { |label, source| option_tag(label, source, selected_target) }
      section.present? ? [content_tag(:option, section.libelle, disabled: true), *options] : options
    end
  end

  def option_tag(label, source, selected)
    content_tag(:option, label, value: source.to_json, selected: source == selected)
  end

  def empty_target_for_select
    [[t('.select'), empty.to_json]]
  end

  def column_mode?
    !@champ_value_in_condition
  end

  # Découper par visibilité avant le regroupement par section : sinon les annotations tombent
  # sous le dernier titre public, sans séparateur.
  def sources_by_visibility
    @sources_by_visibility ||= @source_tdcs.partition(&:public?).then do |public_tdcs, private_tdcs|
      { public: sources_by_section(public_tdcs), private: sources_by_section(private_tdcs) }
    end
  end

  def sources_by_section(tdcs)
    index_by_top_section(tdcs)
      .transform_values { to_sources(it) }
      .compact_blank
  end

  def index_by_top_section(tdcs)
    last_section = nil
    tdcs.each_with_object(Hash.new { |h, k| h[k] = [] }) do |tdc, h|
      if top_section?(tdc)
        last_section = tdc
      else
        h[last_section] << tdc
      end
    end
  end

  def top_section?(tdc) = self.class.top_section?(tdc)

  def to_sources(tdcs) = column_mode? ? to_champ_column_values(tdcs) : to_champ_values(tdcs)

  def target_columns(tdc) = self.class.target_columns(tdc, procedure_id: @procedure.id)

  def to_champ_column_values(tdcs)
    tdcs
      .flat_map { target_columns(it) }
      .map { |column| [column.label, champ_column_value(column)] }
  end

  def to_champ_values(tdcs)
    tdcs
      .filter(&:conditionable?)
      .map { |tdc| [tdc.libelle, champ_value(tdc.stable_id)] }
  end

  def operator_tag(operator_name, targeted_champ, row_index)
    operators_for_select = compatibles_operators_for_select(targeted_champ)

    current_operator_invalid = !operators_for_select.map(&:second).include?(operator_name)

    if current_operator_invalid
      operators_for_select = [[t('.select'), EmptyOperator.name]] + operators_for_select
    end

    select_tag(
      input_name_for('operator_name'),
      options_for_select(operators_for_select, selected: operator_name),
      id: input_id_for('operator_name', row_index),
      class: { 'fr-select': true, alert: current_operator_invalid }
    )
  end

  def compatibles_operators_for_select(left)
    case left.type(@source_tdcs)
    when ChampValue::CHAMP_VALUE_TYPE.fetch(:boolean)
      [
        [t('is', scope: 'logic'), Eq.name],
        [t('is_not', scope: 'logic'), NotEq.name],
      ]
    when ChampValue::CHAMP_VALUE_TYPE.fetch(:empty)
      [
        [t('is', scope: 'logic'), EmptyOperator.name],
      ]
    when ChampValue::CHAMP_VALUE_TYPE.fetch(:enum)
      [
        [t('is', scope: 'logic'), Eq.name],
        [t('is_not', scope: 'logic'), NotEq.name],
      ]
    when ChampValue::CHAMP_VALUE_TYPE.fetch(:commune_enum), ChampValue::CHAMP_VALUE_TYPE.fetch(:epci_enum), ChampValue::CHAMP_VALUE_TYPE.fetch(:address)
      [
        [t(InDepartementOperator.name, scope: 'logic.operators'), InDepartementOperator.name],
        [t(NotInDepartementOperator.name, scope: 'logic.operators'), NotInDepartementOperator.name],
        [t(InRegionOperator.name, scope: 'logic.operators'), InRegionOperator.name],
        [t(NotInRegionOperator.name, scope: 'logic.operators'), NotInRegionOperator.name],
      ]
    when ChampValue::CHAMP_VALUE_TYPE.fetch(:departement_enum)
      [
        [t('is', scope: 'logic'), Eq.name],
        [t('is_not', scope: 'logic'), NotEq.name],
        [t(InRegionOperator.name, scope: 'logic.operators'), InRegionOperator.name],
        [t(NotInRegionOperator.name, scope: 'logic.operators'), NotInRegionOperator.name],
      ]
    when ChampValue::CHAMP_VALUE_TYPE.fetch(:enums)
      [
        [t(IncludeOperator.name, scope: 'logic.operators'), IncludeOperator.name],
        [t(ExcludeOperator.name, scope: 'logic.operators'), ExcludeOperator.name],
      ]
    when ChampValue::CHAMP_VALUE_TYPE.fetch(:number)
      [Eq, LessThan, GreaterThan, LessThanEq, GreaterThanEq]
        .map(&:name)
        .map { |name| [t(name, scope: 'logic.operators'), name] }
    else
      []
    end
  end

  def right_operand_tag(left, right, row_index, operator_name)
    right_invalid = !current_right_valid?(left, right)

    case left.type(@source_tdcs)
    when :boolean
      booleans_for_select = [[t('utils.yes'), constant(true).to_json], [t('utils.no'), constant(false).to_json]]

      if right_invalid
        booleans_for_select = empty_target_for_select + booleans_for_select
      end

      select_tag(
        input_name_for('value'),
        options_for_select(booleans_for_select, right.to_json),
        id: input_id_for('value', row_index),
        class: { 'fr-select': true, alert: right_invalid }
      )
    when :empty
      select_tag(
        input_name_for('value'),
        options_for_select(empty_target_for_select),
        id: input_id_for('value', row_index),
        class: 'fr-select'
      )
    when :enum, :enums, :commune_enum, :epci_enum, :departement_enum, :address
      enums_for_select = left.options(@source_tdcs, operator_name)

      if right_invalid
        enums_for_select = empty_target_for_select + enums_for_select
      end

      select_tag(
        input_name_for('value'),
        options_for_select(enums_for_select, right.value),
        id: input_id_for('value', row_index),
        class: { 'fr-select': true, alert: right_invalid }
      )
    when :number
      text_field_tag(
        input_name_for('value'),
        right.value,
        required: true,
        id: input_id_for('value', row_index),
        class: { 'fr-select': true, alert: right_invalid }
      )
    else
      text_field_tag(input_name_for('value'), '', id: input_id_for('value', row_index), class: 'fr-input')
    end
  end

  def current_right_valid?(left, right)
    Logic.compatible_type?(left, right, @source_tdcs)
  end

  def add_condition_tag
    tag.button(
      t('.add_condition'),
      formaction: add_condition_path,
      formnovalidate: true,
      class: 'fr-btn fr-btn--secondary fr-btn--sm fr-icon-add-circle-line fr-btn--icon-left'
    )
  end

  def delete_condition_tag(row_index)
    tag.button(
      class: "fr-btn fr-btn--sm fr-btn--tertiary fr-icon-delete-line",
      title: t('.remove_a_row'),
      formaction: delete_condition_path(row_index),
      formmethod: 'delete',
      formnovalidate: true
    )
  end

  def input_name_for(name)
    "#{input_prefix}[rows][][#{name}]"
  end
end
