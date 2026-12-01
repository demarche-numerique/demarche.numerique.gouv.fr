# frozen_string_literal: true

module Types::Champs::Descriptor
  class TextareaChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Texte long ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
