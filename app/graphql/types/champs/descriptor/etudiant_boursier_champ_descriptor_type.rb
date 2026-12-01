# frozen_string_literal: true

module Types::Champs::Descriptor
  class EtudiantBoursierChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Statut étudiant boursier ». Sa valeur se lit dans un `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
