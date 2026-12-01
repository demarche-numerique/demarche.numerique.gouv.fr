# frozen_string_literal: true

module Types::Champs::Descriptor
  class AAHChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Statut allocation adulte handicapé ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
