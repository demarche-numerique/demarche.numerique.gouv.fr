# frozen_string_literal: true

module Types
  class CorrectionType < Types::BaseObject
    description "Demande de correction adressée à l’usager."

    class CorrectionReason < Types::BaseEnum
      description "Motif d’une demande de correction."

      # i18n-tasks-use t('dossier_correction.reasons.incorrect'), t('dossier_correction.reasons.incomplete'), t('dossier_correction.reasons.outdated')
      DossierCorrection.reasons.each do |symbol_name, string_name|
        value(string_name,
          I18n.t(symbol_name, scope: [:activerecord, :attributes, :dossier_correction, :reasons]),
          value: symbol_name)
      end
    end

    field :reason, CorrectionReason, "Motif de la demande de correction.", null: false
    field :date_resolution, GraphQL::Types::ISO8601DateTime, "Date à laquelle l’usager a corrigé son dossier. Nulle tant que la correction est en attente.", null: true

    def date_resolution
      object.resolved_at
    end

    def message
      object.commentaire
    end
  end
end
