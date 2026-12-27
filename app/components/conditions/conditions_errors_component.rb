# frozen_string_literal: true

class Conditions::ConditionsErrorsComponent < ApplicationComponent
  def initialize(condition:, source_tdcs:, block: nil)
    @condition, @source_tdcs, @block = condition, source_tdcs, block
  end

  private

  def errors = to_html_list(messages)

  def messages
    @messages ||= begin
      errors = @condition ? Logic.errors(@condition, @source_tdcs, block: @block).uniq : []

      # if a tdc is not available (has been removed for example)
      # it causes a lot of errors (incompatible type for example)
      # only the root cause is displayed
      if errors.include?({ type: :not_available })
        [t('not_available', scope: '.errors')]
      else
        errors.filter_map { humanize(it) }
      end
    end
  end

  def to_html_list(messages)
    messages
      .map { |message| tag.li(message) }
      .then { |lis| tag.ul(lis.reduce(&:+)) }
  end

  def humanize(error)
    case error
    in { type: :not_available }
    in { type: :incompatible, stable_id: nil }
      t('not_available', scope: '.errors')
    in { type: :unmanaged, stable_id: stable_id }
      targeted_champ = source_tdc(stable_id)
      t('unmanaged',
        scope: '.errors',
        libelle: targeted_champ.libelle,
        type_champ: t(targeted_champ.type_champ, scope: 'activerecord.attributes.type_de_champ.type_champs')&.downcase)
    in { type: :incompatible, stable_id: stable_id, right: right, operator_name: operator_name }
      targeted_champ = source_tdc(stable_id)
      t('incompatible', scope: '.errors',
        libelle: targeted_champ.libelle,
        type_champ: t(targeted_champ.type_champ, scope: 'activerecord.attributes.type_de_champ.type_champs')&.downcase,
        operator: t(operator_name, scope: 'logic.operators').downcase,
        right: right.to_s.downcase)
    in { type: :required_number, operator_name: operator_name }
      t('required_number', scope: '.errors',
        operator: t(operator_name, scope: 'logic.operators'))
    in { type: :not_included, stable_id: stable_id, right: right }
      targeted_champ = source_tdc(stable_id)
      t('not_included', scope: '.errors',
        libelle: targeted_champ.libelle,
        right: right.to_s.downcase)
    in { type: :required_list }
      t('required_list', scope: '.errors')
    in { type: :required_include, operator_name: "Logic::Eq" }
      t("required_include.eq", scope: '.errors')
    in { type: :required_include, operator_name: "Logic::NotEq" }
      t("required_include.not_eq", scope: '.errors')
    in { type: :empty_options, stable_id: stable_id }
      targeted_champ = source_tdc(stable_id)
      t('empty_options', scope: '.errors',
        libelle: targeted_champ.libelle)
    in { type: :contradiction, stable_id: stable_id, comparisons: comparisons, limits: limits, branch: true }
      targeted_champ = source_tdc(stable_id)
      t('limited_branch', scope: '.errors',
        count: comparisons.size,
        libelle: targeted_champ.libelle,
        comparisons: comparisons.map { humanize_comparison(it) }.to_sentence,
        limits: humanize_limits(limits))
    in { type: :contradiction, stable_id: stable_id, comparisons: comparisons, branch: true }
      targeted_champ = source_tdc(stable_id)
      t('contradiction_branch', scope: '.errors',
        count: comparisons.size,
        libelle: targeted_champ.libelle,
        comparisons: comparisons.map { humanize_comparison(it) }.to_sentence)
    in { type: :contradiction, stable_id: stable_id, comparisons: comparisons, limits: limits }
      targeted_champ = source_tdc(stable_id)
      t('limited', scope: '.errors',
        count: comparisons.size,
        libelle: targeted_champ.libelle,
        comparisons: comparisons.map { humanize_comparison(it) }.to_sentence,
        limits: humanize_limits(limits))
    in { type: :contradiction, stable_id: stable_id, comparisons: comparisons }
      targeted_champ = source_tdc(stable_id)
      t('contradiction', scope: '.errors',
        count: comparisons.size,
        libelle: targeted_champ.libelle,
        comparisons: comparisons.map { humanize_comparison(it) }.to_sentence)
    in { type: :unreachable, stable_id: stable_id, branch: true }
      targeted_champ = source_tdc(stable_id)
      t('unreachable_branch', scope: '.errors', libelle: targeted_champ.libelle)
    in { type: :unreachable, stable_id: stable_id }
      targeted_champ = source_tdc(stable_id)
      t('unreachable', scope: '.errors', libelle: targeted_champ.libelle)
    in { type: :hidden_block, branch: true }
      t('hidden_block_branch', scope: '.errors', libelle: @block.libelle)
    in { type: :hidden_block }
      t('hidden_block', scope: '.errors', libelle: @block.libelle)
    else
      nil
    end
  end

  def source_tdc(stable_id) = @source_tdcs.find { it.stable_id == stable_id }

  def humanize_limits(limits)
    case limits
    in { min: Numeric => min, max: Numeric => max }
      t('limits.between', scope: '.errors', min: humanize_number(min), max: humanize_number(max))
    in { min: Numeric => min }
      t('limits.min', scope: '.errors', min: humanize_number(min))
    in { max: Numeric => max }
      t('limits.max', scope: '.errors', max: humanize_number(max))
    end
  end

  # A decimal bound typed as a whole number reads as one
  def humanize_number(number) = (number.is_a?(Float) && number == number.to_i ? number.to_i : number).to_s

  # A row as the editor reads it, the champ aside: « est dans la région Bretagne »
  def humanize_comparison(comparison)
    t('comparison', scope: '.errors', comparison: "#{operator_label(comparison).downcase} #{humanize_value(comparison)}")
  end

  # The label the editor gives the operator (see
  # ConditionsComponent#compatibles_operators_for_select): « est » and
  # « n’est pas » for anything but a number
  def operator_label(comparison)
    case comparison
    when Logic::NotEq then t('is_not', scope: 'logic')
    when Logic::Eq
      comparison.left.type(@source_tdcs) == :number ? t(comparison.class.name, scope: 'logic.operators') : t('is', scope: 'logic')
    else t(comparison.class.name, scope: 'logic.operators')
    end
  end

  # The label the admin picked (a region name, a departement, a choice) rather
  # than the value stored behind it
  def humanize_value(comparison)
    label, _value = comparison.left.options(@source_tdcs, comparison.class.name)&.find { |_label, value| value == comparison.right.value }

    label || comparison.right.to_s.downcase
  end

  def render? = messages.present?
end
