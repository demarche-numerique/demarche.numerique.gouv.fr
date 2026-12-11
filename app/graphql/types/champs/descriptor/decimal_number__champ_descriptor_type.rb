# frozen_string_literal: true

module Types::Champs::Descriptor
  class DecimalNumberChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:decimal_number]} ». Sa valeur se lit dans un `DecimalNumberChamp`."
    implements Types::ChampDescriptorType
  end
end
