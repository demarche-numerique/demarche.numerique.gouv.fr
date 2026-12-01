# frozen_string_literal: true

module Types::Champs::Descriptor
  class EtudiantBoursierChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:etudiant_boursier]} ». Sa valeur se lit avec le fragment `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
