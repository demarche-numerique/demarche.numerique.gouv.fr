# frozen_string_literal: true

module Mutations
  class DossierDesarchiver < Mutations::BaseMutation
    description "Désarchiver le dossier."

    argument :dossier_id, ID, "Identifiant du dossier.", required: true, loads: Types::DossierType
    argument :instructeur_id, ID, "Instructeur qui prend la décision sur le dossier.", required: true, loads: Types::ProfileType

    field :dossier, Types::DossierType, "Dossier modifié. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(dossier:, instructeur:)
      dossier.desarchiver!

      { dossier: }
    end

    def authorized?(dossier:, instructeur:)
      if !dossier.archived?
        return false, { errors: ["Un dossier non archivé ne peut pas être désarchivé"] }
      end

      dossier_authorized_for?(dossier, instructeur)
    end
  end
end
