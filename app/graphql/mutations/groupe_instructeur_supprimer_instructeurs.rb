# frozen_string_literal: true

module Mutations
  class GroupeInstructeurSupprimerInstructeurs < Mutations::BaseMutation
    description "Supprimer des instructeurs d’un groupe instructeur."

    argument :groupe_instructeur_id, ID, "Identifiant du groupe instructeur.", required: true, loads: Types::GroupeInstructeurType
    argument :instructeurs, [Types::ProfileInput], "Instructeurs à supprimer.", required: true

    field :groupe_instructeur, Types::GroupeInstructeurType, "Groupe instructeur modifié. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(groupe_instructeur:, instructeurs:)
      ids, emails = partition_instructeurs_by(instructeurs)
      instructeurs = groupe_instructeur.instructeurs.find_all_by_identifier(ids:, emails:)

      if instructeurs.present?
        instructeurs.each { groupe_instructeur.remove(_1) }

        groupe_instructeur.reload

        instructeurs.each do |instructeur|
          GroupeInstructeurMailer
            .notify_removed_instructeur(groupe_instructeur, instructeur, current_administrateur.email)
            .deliver_later
        end
      end

      { groupe_instructeur: }
    end
  end
end
