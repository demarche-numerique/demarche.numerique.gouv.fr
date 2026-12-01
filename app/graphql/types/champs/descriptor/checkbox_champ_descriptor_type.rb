# frozen_string_literal: true

module Types::Champs::Descriptor
  class CheckboxChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Case à cocher seule ». Sa valeur se lit dans un `CheckboxChamp`."
    implements Types::ChampDescriptorType
  end
end
