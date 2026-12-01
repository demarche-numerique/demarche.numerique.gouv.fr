# frozen_string_literal: true

module Types::Champs::Descriptor
  class IntegerNumberChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Nombre entier ». Sa valeur se lit dans un `IntegerNumberChamp`."
    implements Types::ChampDescriptorType
  end
end
