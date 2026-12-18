# frozen_string_literal: true

module Types::Champs::Descriptor
  class ExplicationChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:explication]} ». Se lit dans un dossier avec le fragment `ExplicationChamp`."
    implements Types::ChampDescriptorType

    field :collapsible_explanation_enabled, Boolean, "Un texte complémentaire repliable est-il affiché sous l’explication ?", null: true
    field :collapsible_explanation_text, String, "Texte complémentaire repliable, affiché sous l’explication.", null: true

    def collapsible_explanation_enabled
      object.collapsible_explanation_enabled?
    end

    def collapsible_explanation_text
      object.collapsible_explanation_text
    end
  end
end
