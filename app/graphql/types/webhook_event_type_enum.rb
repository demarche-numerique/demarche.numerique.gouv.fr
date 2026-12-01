# frozen_string_literal: true

class Types::WebhookEventTypeEnum < Types::BaseEnum
  description "Types d’évènements auxquels un webhook peut être abonné."

  DESCRIPTIONS = {
    "application_submitted" => "Le dossier a été déposé.",
    "application_review_started" => "Le dossier est passé en instruction.",
    "application_approved" => "Le dossier a été accepté.",
    "application_rejected" => "Le dossier a été refusé.",
    "application_dismissed" => "Le dossier a été classé sans suite.",
    "application_returned_to_submitted" => "Le dossier est repassé en construction.",
    "application_review_reopened" => "Le dossier est repassé en instruction : la décision a été annulée.",
    "application_updated" => "Des modifications du dossier en construction ont été déposées.",
    "application_changes_requested" => "Une correction du dossier a été demandée.",
    "application_review_group_changed" => "Le dossier a changé de groupe instructeur après son dépôt.",
    "application_deleted" => "Le dossier a été supprimé : l’administration ne le voit plus.",
    "application_restored" => "Le dossier supprimé a été restauré : l’administration le voit de nouveau.",
    "message_sent" => "Un message a été envoyé sur le dossier.",
    "opinion_requested" => "Un avis a été demandé à un expert.",
    "opinion_submitted" => "Un expert a rendu son avis.",
    "label_added" => "Un label a été ajouté au dossier.",
    "label_removed" => "Un label a été retiré du dossier.",
  }.freeze

  Webhook::EVENT_TYPES.each do |event_type|
    value event_type, DESCRIPTIONS.fetch(event_type), value: event_type
  end
end
