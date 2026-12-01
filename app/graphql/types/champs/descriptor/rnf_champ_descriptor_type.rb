# frozen_string_literal: true

module Types::Champs::Descriptor
  class RNFChampDescriptorType < Types::BaseObject
    description "Description d’un champ « RNF (Répertoire national des fondations) ». Sa valeur se lit dans un `RNFChamp`."
    implements Types::ChampDescriptorType
  end
end
