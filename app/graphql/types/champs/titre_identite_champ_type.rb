# frozen_string_literal: true

module Types::Champs
  class TitreIdentiteChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:piece_justificative]} » de nature « titre d’identité ». Les fichiers d’un titre d’identité ne sont pas exposés par l’API."
    implements Types::ChampType

    # Constants moved from deleted TypesDeChamp::TitreIdentiteTypeDeChamp (kept for GraphQL backward compatibility)
    FRANCE_CONNECT = 'france_connect'
    PIECE_JUSTIFICATIVE = 'piece_justificative'

    class TitreIdentiteGrantTypeType < Types::BaseEnum
      description "Mode de transmission d’un titre d’identité."

      value(FRANCE_CONNECT, "FranceConnect (n’est plus utilisé).")
      value(PIECE_JUSTIFICATIVE, "Pièce justificative.")
    end

    field :grant_type, TitreIdentiteGrantTypeType, "Mode de transmission du titre d’identité : toujours `piece_justificative`.", null: false
    field :filled, Boolean, "Un titre d’identité a-t-il été joint ?", null: false

    def grant_type
      PIECE_JUSTIFICATIVE
    end

    def filled
      object.piece_justificative_file.attached?
    end
  end
end
