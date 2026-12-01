# frozen_string_literal: true

module Types::Champs::Descriptor
  class IntegerNumberChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:integer_number]} ». Sa valeur se lit avec le fragment `IntegerNumberChamp`."
    implements Types::ChampDescriptorType
  end
end
