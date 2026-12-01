# frozen_string_literal: true

module Types::Champs::Descriptor
  class ReferentielChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Référentiel configurable ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
