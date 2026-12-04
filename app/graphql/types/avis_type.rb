# frozen_string_literal: true

module Types
  class AvisType < Types::BaseObject
    description "Avis demandé à un expert sur un dossier."

    global_id_field :id, description: "Identifiant de l’avis."

    field :question, String, "Texte de la demande d’avis.", null: false, method: :introduction
    field :reponse, String, "Réponse de l’expert. Nulle tant qu’il n’a pas répondu.", null: true, method: :answer
    field :question_label, String, "Question fermée (oui/non) posée à l’expert, le cas échéant.", null: true
    field :question_answer, Boolean, "Réponse de l’expert à la question fermée.", null: true
    field :date_question, GraphQL::Types::ISO8601DateTime, "Date de la demande d’avis.", null: false, method: :created_at
    field :date_reponse, GraphQL::Types::ISO8601DateTime, "Date de dernière modification de l’avis, qui correspond à la réponse une fois que l’expert a répondu.", null: true, method: :updated_at

    field :attachment, Types::File, null: true, deprecation_reason: "Utilisez le champ `attachments` à la place.", extensions: [
      { Extensions::Attachment => { attachment: :piece_justificative_file } },
    ]
    field :attachments, [Types::File], "Pièces jointes à la réponse de l’expert.", null: false, extensions: [
      { Extensions::Attachment => { attachment: :piece_justificative_file, as: :multiple } },
    ]

    field :instructeur, Types::ProfileType, null: false, method: :claimant, deprecation_reason: "Utilisez le champ `claimant` à la place."
    field :claimant, Types::ProfileType, "Instructeur ou expert qui a demandé l’avis.", null: true
    field :expert, Types::ProfileType, "Expert sollicité.", null: true
  end
end
