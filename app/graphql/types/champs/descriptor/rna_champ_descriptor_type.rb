# frozen_string_literal: true

module Types::Champs::Descriptor
  class RNAChampDescriptorType < Types::BaseObject
    description "Description d’un champ « RNA (Répertoire national des associations) ». Sa valeur se lit dans un `RNAChamp`."
    implements Types::ChampDescriptorType
  end
end
