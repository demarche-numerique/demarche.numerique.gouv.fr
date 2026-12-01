# frozen_string_literal: true

module Types::Champs::Descriptor
  class ExplicationChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Explication ». Se lit dans un dossier comme un `ExplicationChamp`."
    implements Types::ChampDescriptorType

    field :collapsible_explanation_enabled, Boolean, "Le texte complémentaire est-il replié par défaut ?", null: true
    field :collapsible_explanation_text, String, "Texte complémentaire, affiché replié sous l’explication.", null: true

    def collapsible_explanation_enabled
      object.collapsible_explanation_enabled?
    end

    def collapsible_explanation_text
      object.collapsible_explanation_text
    end
  end
end
