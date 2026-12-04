# frozen_string_literal: true

module Types::Champs
  class HeaderSectionChampType < Types::BaseObject
    description "Titre de section du formulaire, sans valeur saisie."
    implements Types::ChampType

    field :level, Int, "Niveau du titre : 1 pour une section, 2 et plus pour les sous-sections.", null: false
  end
end
