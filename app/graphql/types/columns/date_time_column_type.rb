# frozen_string_literal: true

module Types::Columns
  class DateTimeColumnType < Types::BaseObject
    description "Colonne dont la valeur est une date et heure."

    implements Types::ColumnType

    field :value, GraphQL::Types::ISO8601DateTime, "Valeur de la colonne.", null: true, extras: [:parent]

    def value(parent:)
      object.value(parent)
    end
  end
end
