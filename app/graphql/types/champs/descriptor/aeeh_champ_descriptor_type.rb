# frozen_string_literal: true

module Types::Champs::Descriptor
  class AEEHChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Statut allocation d’éducation de l’enfant handicapé ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
