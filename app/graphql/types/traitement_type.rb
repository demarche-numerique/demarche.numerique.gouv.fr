# frozen_string_literal: true

module Types
  class TraitementType < Types::BaseObject
    class TraitementEvent < Types::BaseEnum
      description "Évènement à l’origine d’un changement d’état de dossier."

      DESCRIPTIONS = {
        depose: "Dossier déposé par l’usager.",
        depose_correction_usager: "Modifications déposées par l’usager sur son dossier en construction.",
        depose_correction_instructeur: "Modifications déposées par un instructeur sur le dossier en construction.",
        passe_en_instruction: "Passé en instruction.",
        accepte: "Accepté.",
        refuse: "Refusé.",
        classe_sans_suite: "Classé sans suite.",
        repasse_en_construction: "Repassé en construction.",
        repasse_en_instruction: "Repassé en instruction.",
        passe_en_instruction_automatiquement: "Passé en instruction automatiquement.",
        accepte_automatiquement: "Accepté automatiquement.",
        refuse_automatiquement: "Refusé automatiquement.",
      }.freeze

      Traitement::EVENT.each_key do |event|
        value(event, DESCRIPTIONS.fetch(event), value: event)
      end
    end

    description "Changement d’état d’un dossier."

    global_id_field :id, description: "Identifiant du changement d’état."
    field :state, Types::DossierType::DossierState, null: false, deprecation_reason: 'Utilisez le champ `event` à la place.'
    field :event, TraitementEvent, "Évènement à l’origine du changement d’état.", null: false
    field :date_traitement, GraphQL::Types::ISO8601DateTime, "Date du changement d’état.", null: false, method: :processed_at
    field :email_agent_traitant, String, "Adresse électronique de l’instructeur à l’origine du changement. Nulle pour un changement fait par l’usager ou automatiquement.", null: true, method: :instructeur_email
    field :motivation, String, "Motivation de la décision, le cas échéant.", null: true
    field :revision, Types::RevisionType, "Révision de la démarche sur laquelle était le dossier lors du changement d’état.", null: true
    field :changed_columns, [Types::ColumnType], "Valeurs modifiées, colonne par colonne.", null: false

    def revision
      dataloader.with(Sources::Association, revision: :procedure).load(object)
    end
  end
end
