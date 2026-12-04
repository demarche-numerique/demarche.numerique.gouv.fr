# frozen_string_literal: true

module Types::Champs::Descriptor
  class RNAChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:rna]} ». Sa valeur se lit dans un `RNAChamp`."
    implements Types::ChampDescriptorType
  end
end
