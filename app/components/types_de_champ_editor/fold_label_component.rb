# frozen_string_literal: true

# Whose content a fold button folds, for assistive technologies. Streams render
# it again when the type de champ takes another libellé: its list item is not.
class TypesDeChampEditor::FoldLabelComponent < ApplicationComponent
  def initialize(type_de_champ:)
    @type_de_champ = type_de_champ
  end

  def id = dom_id(@type_de_champ, :fold_label)

  def call
    tag.span(t('.of', libelle: @type_de_champ.libelle.presence || type_label), id:, class: 'fr-sr-only')
  end

  private

  def type_label
    t(@type_de_champ.type_champ, scope: 'activerecord.attributes.type_de_champ.type_champs', app_name: APPLICATION_NAME)
  end
end
