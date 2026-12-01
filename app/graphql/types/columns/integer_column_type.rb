# frozen_string_literal: true

module Types::Columns
  class IntegerColumnType < Types::BaseObject
    description "Colonne dont la valeur est un nombre entier."

    implements Types::ColumnType

    field :value, GraphQL::Types::BigInt, "Valeur de la colonne.", null: true, extras: [:parent]

    def value(parent:)
      object.value(parent)
    end
  end
end
