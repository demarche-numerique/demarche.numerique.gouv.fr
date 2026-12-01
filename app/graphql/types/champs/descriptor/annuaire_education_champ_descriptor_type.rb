# frozen_string_literal: true

module Types::Champs::Descriptor
  class AnnuaireEducationChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Établissement scolaire (Annuaire de l’éducation) ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
