# frozen_string_literal: true

module Types::Champs::Descriptor
  class PieceJustificativeChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:piece_justificative]} ». Sa valeur se lit avec le fragment `PieceJustificativeChamp`."
    implements Types::ChampDescriptorType

    field :file_template, Types::File, "Modèle de la pièce à joindre, téléchargeable par l’usager.", null: true, extensions: [
      { Extensions::Attachment => { attachment: :piece_justificative_template } },
    ]
  end
end
