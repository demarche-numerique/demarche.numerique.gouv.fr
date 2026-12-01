# frozen_string_literal: true

module Types::Columns
  class DateColumnType < Types::BaseObject
    description "Colonne dont la valeur est une date."

    implements Types::ColumnType

    field :value, GraphQL::Types::ISO8601Date, "Valeur de la colonne.", null: true, extras: [:parent]

    def value(parent:)
      object.value(parent)
    end
  end
end
