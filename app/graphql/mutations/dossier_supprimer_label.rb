# frozen_string_literal: true

module Mutations
  class DossierSupprimerLabel < Mutations::BaseMutation
    description "Retirer un label d’un dossier."

    argument :dossier_id, ID, "Identifiant du dossier.", required: true, loads: Types::DossierType
    argument :label_id, ID, "Identifiant du label.", required: true, loads: Types::LabelType

    field :dossier, Types::DossierType, "Dossier modifié. Nul en cas d’erreur.", null: true
    field :label, Types::LabelType, "Label retiré.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(dossier:, label:)
      dossier_label = dossier.remove_label(label)

      if dossier_label&.destroyed?
        { dossier:, label: }
      else
        { errors: ['Impossible de supprimer le label'] }
      end
    end

    def authorized?(dossier:, label:, **_args)
      if dossier.labels.exclude?(label)
        [false, { errors: ["Ce label n’est pas associé au dossier"] }]
      else
        true
      end
    end
  end
end
