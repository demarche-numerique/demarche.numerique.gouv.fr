# frozen_string_literal: true

module Mutations
  class GroupeInstructeurAjouterInstructeurs < Mutations::BaseMutation
    description "Ajouter des instructeurs à un groupe instructeur."

    argument :groupe_instructeur_id, ID, "Identifiant du groupe instructeur.", required: true, loads: Types::GroupeInstructeurType
    argument :instructeurs, [Types::ProfileInput], "Instructeurs à ajouter.", required: true

    field :groupe_instructeur, Types::GroupeInstructeurType, "Groupe instructeur modifié. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true
    field :warnings, [Types::WarningMessageType], "Alertes qui n’ont pas empêché la mutation.", null: true

    def resolve(groupe_instructeur:, instructeurs:)
      ids, emails = partition_instructeurs_by(instructeurs)
      added_instructers, invalid_emails = groupe_instructeur.add_instructeurs(ids:, emails:)

      if added_instructers.present?
        groupe_instructeur.reload
        GroupeInstructeurMailer
          .notify_added_instructeurs(groupe_instructeur, added_instructers, current_administrateur.email)
          .deliver_later
      end

      result = { groupe_instructeur: }

      if invalid_emails.present?
        warning = I18n.t('administrateurs.groupe_instructeurs.add_instructeurs.wrong_address',
          count: invalid_emails.size,
          emails: invalid_emails.join(', '))

        result[:warnings] = [warning]
      end

      result
    end
  end
end
