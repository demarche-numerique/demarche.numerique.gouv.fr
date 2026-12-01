# frozen_string_literal: true

module Types::Champs::Descriptor
  class RNFChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:rnf]} ». Sa valeur se lit avec le fragment `RNFChamp`."
    implements Types::ChampDescriptorType
  end
end
