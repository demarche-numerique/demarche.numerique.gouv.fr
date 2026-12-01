# frozen_string_literal: true

module Types::Champs::Descriptor
  class PhoneChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:phone]} ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
