# frozen_string_literal: true

module Types::Champs::Descriptor
  class EpciChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:epci]} ». Sa valeur se lit avec le fragment `EpciChamp`."
    implements Types::ChampDescriptorType
  end
end
