# frozen_string_literal: true

module Mutations
  class DossierAccepter < Mutations::BaseMutation
    include DossierHelper

    description "Accepter le dossier."

    argument :dossier_id, ID, "Identifiant du dossier.", required: true, loads: Types::DossierType
    argument :instructeur_id, ID, "Instructeur qui prend la décision sur le dossier.", required: true, loads: Types::ProfileType
    argument :motivation, String, "Motivation de l’acceptation, communiquée à l’usager.", required: false
    argument :justificatif, ID, "Justificatif de la décision : identifiant signé d’un fichier téléversé avec la mutation `createDirectUpload`.", required: false
    argument :disable_notification, Boolean, "Ne pas envoyer d’email de notification à l’usager.", required: false, default_value: false

    field :dossier, Types::DossierType, "Dossier modifié. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(dossier:, instructeur:, motivation: nil, justificatif: nil, disable_notification:)
      dossier.accepter!(instructeur:, motivation:, justificatif:, disable_notification:)

      { dossier: }
    rescue ActiveRecord::RecordInvalid => e
      { errors: e.record.errors.full_messages }
    end

    def authorized_before_load?(justificatif: nil, **args)
      if justificatif.present?
        validate_blob(justificatif)
      else
        true
      end
    end

    def authorized?(dossier:, instructeur:, **args)
      if dossier.en_instruction? && dossier.awaiting_external_verification?
        return false, { errors: ["Les informations du SIRET du dossier ne sont pas complètes. Veuillez réessayer plus tard."] }
      elsif !dossier.en_instruction? || !dossier.can_terminer?
        return false, { errors: ["Le dossier est déjà #{dossier_display_state(dossier, lower: true)}"] }
      end

      dossier_authorized_for?(dossier, instructeur)
    end
  end
end
