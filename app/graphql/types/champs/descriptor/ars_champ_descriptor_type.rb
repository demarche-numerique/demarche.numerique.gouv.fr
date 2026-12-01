# frozen_string_literal: true

module Types::Champs::Descriptor
  class ARSChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Statut allocation de rentrée scolaire ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
