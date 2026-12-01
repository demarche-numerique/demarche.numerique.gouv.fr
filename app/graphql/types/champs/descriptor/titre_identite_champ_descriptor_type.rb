# frozen_string_literal: true

module Types::Champs::Descriptor
  class TitreIdentiteChampDescriptorType < Types::BaseObject
    description "Obsolète : les titres d’identité sont désormais des pièces à joindre de nature « titre d’identité » (voir `PieceJustificativeChampDescriptor`), plus aucun champ n’est de ce type. Conservé pour ne pas invalider les requêtes existantes."
    implements Types::ChampDescriptorType
  end
end
