# frozen_string_literal: true

module Types::Champs
  class ExplicationChampType < Types::BaseObject
    description "Texte d’explication affiché dans le formulaire, sans valeur saisie."
    implements Types::ChampType
  end
end
