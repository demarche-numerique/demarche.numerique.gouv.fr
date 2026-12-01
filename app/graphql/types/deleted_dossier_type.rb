# frozen_string_literal: true

module Types
  class DeletedDossierType < Types::BaseObject
    class DeletedDossierReasonType < Types::BaseEnum
      description "Motif de suppression d’un dossier."

      DeletedDossier.reasons.keys.each do |reason|
        value(reason, I18n.t!(reason, scope: [:activerecord, :attributes, :deleted_dossier, :reason], locale: :fr), value: reason)
      end
    end

    description "Dossier supprimé, ou en attente de suppression définitive."

    global_id_field :id, description: "Identifiant du dossier supprimé."
    field :number, Int, "Numéro du dossier supprimé.", null: false

    field :state, Types::DossierType::DossierState, "État du dossier au moment de sa suppression.", null: false
    field :reason, DeletedDossierReasonType, "Motif de la suppression.", null: false

    field :date_supression, GraphQL::Types::ISO8601DateTime, "Date de suppression.", null: false

    def self.authorized?(object, context)
      context.authorized_demarche?(context.dataloader.with(Sources::Association, :procedure).load(object))
    end

    def date_supression
      if object.is_a?(Dossier)
        # The historical date, and the expiration for the dossiers it did not cover.
        object.hidden_by_administration_at || (object.hidden_by_user_at if object.en_construction?) || object.hidden_by_expired_at
      else
        object.deleted_at
      end
    end

    def number
      if object.is_a?(Dossier)
        object.id
      else
        object.dossier_id
      end
    end

    def reason
      if object.is_a?(Dossier)
        # restore by the administration clears the reason but keeps an expired dossier hidden,
        # and legacy expired dossiers carry reasons the enum does not know
        if DeletedDossier.reasons.key?(object.hidden_by_reason) || !object.hidden_by_expired?
          object.hidden_by_reason
        else
          'expired'
        end
      else
        object.reason
      end
    end
  end
end
