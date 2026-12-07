# frozen_string_literal: true

module Mutations
  class WebhookActiver < Mutations::BaseMutation
    description "Activer un webhook (après une désactivation manuelle ou automatique). Les évènements en attente sont livrés dans l’ordre. Refusé tant que l’URL n’est pas sur un domaine autorisé : modifiez-la avec `webhookModifier`."

    argument :webhook, ID, "Identifiant du webhook.", required: true, loads: Types::WebhookType

    field :webhook, Types::WebhookType, null: true
    field :errors, [Types::ValidationErrorType], null: true

    def resolve(webhook:)
      # a url saved before the check passes it to be enabled again
      if !webhook.url_allowed?
        webhook.errors.add(:url, :not_allowed, contact_email: CONTACT_EMAIL)
        return { errors: webhook.errors.full_messages }
      end

      webhook.enabled? ? webhook.clear_backoff! : webhook.reactivate!
      Webhooks::DeliveryJob.perform_later(webhook.id)

      { webhook: }
    end
  end
end
