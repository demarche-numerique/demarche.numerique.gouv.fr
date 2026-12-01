# frozen_string_literal: true

module Types::Champs::Descriptor
  class HeaderSectionChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:header_section]} ». Sa valeur se lit dans un `HeaderSectionChamp`."
    implements Types::ChampDescriptorType

    field :level, Int, "Niveau du titre : 1 pour une section, 2 et plus pour les sous-sections.", null: false
  end
end
