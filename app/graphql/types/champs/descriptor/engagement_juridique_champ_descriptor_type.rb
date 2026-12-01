# frozen_string_literal: true

module Types::Champs::Descriptor
  class EngagementJuridiqueChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:engagement_juridique]} ». Sa valeur se lit avec le fragment `EngagementJuridiqueChamp`."
    implements Types::ChampDescriptorType
  end
end
