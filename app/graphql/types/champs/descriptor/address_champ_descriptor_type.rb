# frozen_string_literal: true

module Types::Champs::Descriptor
  class AddressChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Adresse ». Sa valeur se lit dans un `AddressChamp`."
    implements Types::ChampDescriptorType
  end
end
