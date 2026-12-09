# frozen_string_literal: true

module Mutations
  class WebhookSupprimer < Mutations::BaseMutation
    description "Supprimer un webhook."

    argument :webhook, ID, "Identifiant du webhook.", required: true, loads: Types::WebhookType

    field :id, ID, null: true, description: "Identifiant du webhook supprimé."
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(webhook:)
      webhook.destroy!
      { id: webhook.to_typed_id }
    end
  end
end
