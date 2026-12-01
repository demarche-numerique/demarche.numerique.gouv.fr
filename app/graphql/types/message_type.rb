# frozen_string_literal: true

module Types
  class MessageType < Types::BaseObject
    description "Message de la messagerie d’un dossier."

    global_id_field :id, description: "Identifiant du message."
    field :email, String, "Adresse électronique de l’auteur du message.", null: false
    field :body, String, "Texte du message.", null: false
    field :created_at, GraphQL::Types::ISO8601DateTime, "Date d’envoi du message.", null: false
    field :seen_by_recipient_at, GraphQL::Types::ISO8601DateTime, "Date de lecture du message par son destinataire. Nulle tant que le destinataire ne l’a pas ouvert.", null: true
    field :discarded_at, GraphQL::Types::ISO8601DateTime, "Date de suppression du message. Nulle si le message n’a pas été supprimé.", null: true
    field :attachment, Types::File, null: true, deprecation_reason: "Utilisez le champ `attachments` à la place.", extensions: [
      { Extensions::Attachment => { attachments: :piece_jointe, as: :single } },
    ]
    field :attachments, [Types::File], "Pièces jointes au message.", null: false, extensions: [
      { Extensions::Attachment => { attachments: :piece_jointe } },
    ]
    field :correction, CorrectionType, "Demande de correction portée par le message, le cas échéant.", null: true

    def body
      object.body.nil? ? "" : object.body
    end

    def correction
      dataloader.with(Sources::Association, :dossier_correction).load(object)
    end

    def self.authorized?(object, context)
      context.authorized_demarche?(object.dossier.revision.procedure)
    end
  end
end
