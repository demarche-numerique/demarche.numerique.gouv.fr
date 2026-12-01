# frozen_string_literal: true

module Types::Champs
  class DatetimeChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:datetime]} »."
    implements Types::ChampType

    field :datetime, GraphQL::Types::ISO8601DateTime, "Date et heure saisies (ISO 8601).", null: true

    def datetime
      if object.value.present?
        Time.zone.parse(object.value)
      end
    end
  end
end
