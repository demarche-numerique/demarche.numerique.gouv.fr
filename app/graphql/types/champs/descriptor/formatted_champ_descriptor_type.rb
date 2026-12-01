# frozen_string_literal: true

module Types::Champs::Descriptor
  class FormattedChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Champ formaté ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
