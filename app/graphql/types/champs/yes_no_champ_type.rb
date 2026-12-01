# frozen_string_literal: true

module Types::Champs
  class YesNoChampType < Types::BaseObject
    description "Champ « Oui/Non »."
    implements Types::ChampType

    field :value, Boolean, "`true` pour « Oui », `false` pour « Non », nul si le champ n’est pas renseigné.", null: true

    def value
      object.presence&.true?
    end
  end
end
