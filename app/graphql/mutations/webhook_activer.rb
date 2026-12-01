# frozen_string_literal: true

module Mutations
  class WebhookActiver < Mutations::BaseMutation
    description "Activer un webhook (après une désactivation manuelle ou automatique). Les évènements en attente sont livrés dans l’ordre."

    argument :webhook, ID, "Identifiant du webhook.", required: true, loads: Types::WebhookType

    field :webhook, Types::WebhookType, "Webhook modifié. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(webhook:)
      webhook.enabled? ? webhook.clear_backoff! : webhook.reactivate!
      Webhooks::DeliveryJob.perform_later(webhook.id)

      { webhook: }
    end
  end
end
