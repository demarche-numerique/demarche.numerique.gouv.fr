# frozen_string_literal: true

module Types::Champs::Descriptor
  class FormattedChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:formatted]} ». Sa valeur se lit avec le fragment `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
