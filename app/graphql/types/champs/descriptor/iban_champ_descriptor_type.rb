# frozen_string_literal: true

module Types::Champs::Descriptor
  class IbanChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:iban]} ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
