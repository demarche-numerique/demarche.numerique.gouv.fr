# frozen_string_literal: true

class Logic::Summary
  def initialize(condition, type_de_champs)
    @condition = condition
    @type_de_champs = type_de_champs
  end

  def to_s
    if rule?(@condition)
      rule(@condition)
    elsif @condition.is_a?(Logic::NAryOperator)
      I18n.t('logic.summary.rules', count: @condition.operands.size)
    else
      @condition.to_s(@type_de_champs)
    end
  end

  private

  def rule?(term) = term.is_a?(Logic::BinaryOperator) && term.left.is_a?(Logic::ChampValue)

  def rule(term)
    I18n.t('logic.summary.rule', champ: term.left.to_s(@type_de_champs), operator: operator(term).downcase_first, value: term.right.to_s(@type_de_champs))
  end

  def operator(term)
    case term
    when Logic::NotEq then I18n.t('logic.is_not')
    when Logic::Eq then I18n.t('logic.is')
    else I18n.t(term.class.name, scope: 'logic.operators')
    end
  end
end
