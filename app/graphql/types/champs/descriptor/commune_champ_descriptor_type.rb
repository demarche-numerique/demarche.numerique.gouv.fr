# frozen_string_literal: true

module Types::Champs::Descriptor
  class CommuneChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:communes]} ». Sa valeur se lit avec le fragment `CommuneChamp`."
    implements Types::ChampDescriptorType
  end
end
