# frozen_string_literal: true

module Types::Champs::Descriptor
  class QuotientFamilialChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:quotient_familial]} ». Sa valeur se lit avec le fragment `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
