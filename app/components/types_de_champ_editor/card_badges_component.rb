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
      ([t('.condition', condition: condition_summary), 'fr-badge--orange-terre-battue fr-icon-git-branch-line type-de-champ-card__condition'] if @type_de_champ.condition.present?),
      ([t('.ineligibilite'), 'fr-badge--orange-terre-battue fr-icon-close-circle-line'] if @type_de_champ.used_by_ineligibilite_rules?),
      ([t('.routing'), 'fr-badge--brown-cafe-creme fr-icon-road-map-line'] if @type_de_champ.used_by_routing_rules?),
    ].compact
  end

  def condition_summary
    Logic::Summary.new(@type_de_champ.condition, @type_de_champ.revision.type_de_champs).to_s
  end
end
