# frozen_string_literal: true

# What reads a type de champ, in the header of its card. A stream renders it
# again as its condition comes and goes, without its card being rendered.
class TypesDeChampEditor::CardBadgesComponent < ApplicationComponent
  def initialize(type_de_champ:)
    @type_de_champ = type_de_champ
  end

  def id = dom_id(@type_de_champ, :editor_badges)

  private

  def badges
    [
      ([t('.condition'), 'fr-badge--green-tilleul-verveine fr-icon-lightbulb-line'] if @type_de_champ.condition.present?),
      ([t('.ineligibilite'), 'fr-badge--orange-terre-battue fr-icon-close-circle-line'] if @type_de_champ.used_by_ineligibilite_rules?),
      ([t('.routing'), 'fr-badge--brown-cafe-creme fr-icon-git-branch-line'] if @type_de_champ.used_by_routing_rules?),
    ].compact
  end
end
