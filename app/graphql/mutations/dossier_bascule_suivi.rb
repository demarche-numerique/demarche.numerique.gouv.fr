# frozen_string_literal: true

module Mutations
  class DossierBasculeSuivi < BaseMutation
    include DossierHelper

    description "Suivre ou ne plus suivre un dossier, pour un instructeur."

    argument :dossier_id, ID, "Identifiant du dossier.", required: true, loads: Types::DossierType
    argument :instructeur_id, ID, "Identifiant de l’instructeur.", required: true, loads: Types::ProfileType
    argument :follow, Boolean, "Indique s’il faut suivre (true) ou ne plus suivre (false) le dossier.", default_value: true

    field :dossier, Types::DossierType, "Dossier modifié. Nul en cas d’erreur.", null: true
    field :instructeur, Types::ProfileType, "Instructeur dont le suivi a changé. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(dossier:, instructeur:, follow:)
      if follow
        instructeur.follow(dossier)
      else
        instructeur.unfollow(dossier)
      end

      { dossier:, instructeur:, errors: nil }
    end

    def authorized?(dossier:, instructeur:, **args)
      dossier_authorized_for?(dossier, instructeur)
    end
  end
end
