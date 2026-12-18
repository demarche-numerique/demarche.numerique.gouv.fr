# frozen_string_literal: true

module Types::Champs::Descriptor
  class AEEHChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:aeeh]} ». Sa valeur se lit avec le fragment `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
