# frozen_string_literal: true

module Types::Champs::Descriptor
  class EngagementJuridiqueChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Engagement juridique ». Sa valeur se lit dans un `EngagementJuridiqueChamp`."
    implements Types::ChampDescriptorType
  end
end
