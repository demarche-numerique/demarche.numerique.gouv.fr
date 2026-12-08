# frozen_string_literal: true

webhooks.create(
  :default,
  procedure: procedures.individual,
  url: "https://webhook.exemple.gouv.fr/endpoint",
  label: "Webhook de démonstration",
  event_types: ["application_submitted", "application_approved", "application_rejected"]
)
