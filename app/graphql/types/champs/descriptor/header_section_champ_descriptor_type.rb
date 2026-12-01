# frozen_string_literal: true

module Types::Champs::Descriptor
  class HeaderSectionChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Titre de section ». Se lit dans un dossier comme un `HeaderSectionChamp`."
    implements Types::ChampDescriptorType

    field :level, Int, "Niveau du titre : 1 pour une section, 2 et plus pour les sous-sections.", null: false
  end
end
