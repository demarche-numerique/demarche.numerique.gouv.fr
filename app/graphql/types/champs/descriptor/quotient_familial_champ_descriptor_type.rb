# frozen_string_literal: true

module Types::Champs::Descriptor
  class QuotientFamilialChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Quotient familial ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
