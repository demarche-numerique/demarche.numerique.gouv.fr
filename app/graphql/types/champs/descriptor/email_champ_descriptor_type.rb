# frozen_string_literal: true

module Types::Champs::Descriptor
  class EmailChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Adresse électronique ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
