# frozen_string_literal: true

module Types::Champs::Descriptor
  class PreRempliChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Champ pré-rempli non modifiable ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
