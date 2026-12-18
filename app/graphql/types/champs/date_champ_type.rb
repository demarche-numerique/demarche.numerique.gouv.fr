# frozen_string_literal: true

module Types::Champs
  class DateChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:date]} »."
    implements Types::ChampType

    field :value, GraphQL::Types::ISO8601DateTime, "Date saisie, au format date et heure (ISO 8601).", null: true, deprecation_reason: "Utilisez le champ `date`, ou le fragment `DatetimeChamp` pour un champ « #{Types::TypeDeChampLabel[:datetime]} »."
    field :date, GraphQL::Types::ISO8601Date, "Date saisie (ISO 8601).", null: true

    def value
      if object.value.present?
        Time.zone.parse(object.value)
      end
    end

    def date
      if object.value.present?
        Date.parse(object.value)
      end
    end
  end
end
