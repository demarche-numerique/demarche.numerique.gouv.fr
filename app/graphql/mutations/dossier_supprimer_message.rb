# frozen_string_literal: true

module Mutations
  class DossierSupprimerMessage < Mutations::BaseMutation
    description "Supprimer un message."

    argument :message_id, ID, "Identifiant du message à supprimer.", required: true, loads: Types::MessageType
    argument :instructeur_id, ID, "Instructeur qui supprime le message.", required: true, loads: Types::ProfileType
    argument :cancel_correction,
      GraphQL::Types::Boolean,
      required: false,
      default_value: true,
      description: "Annule automatiquement la demande de correction avant de supprimer le message.",
      deprecation_reason: "Utilisez la mutation `dossierAnnulerDemandeCorrection` avant de supprimer un message avec correction. Ce paramètre sera supprimé dans une future version."

    field :message, Types::MessageType, "Message supprimé. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(message:, cancel_correction:, **args)
      if cancel_correction && message.dossier_correction&.pending?
        message.cancel_correction!
      end

      message.soft_delete!

      { message: }
    end

    def authorized?(message:, instructeur:, cancel_correction:, **args)
      if !message.soft_deletable?(instructeur, cancel_correction:)
        return false, { errors: ["Le message ne peut pas être supprimé"] }
      end
      dossier_authorized_for?(message.dossier, instructeur)
    end
  end
end
