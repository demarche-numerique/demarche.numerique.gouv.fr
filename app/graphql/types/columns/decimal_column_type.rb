# frozen_string_literal: true

module Types::Columns
  class DecimalColumnType < Types::BaseObject
    description "Colonne dont la valeur est un nombre décimal."

    implements Types::ColumnType

    field :value, Float, "Valeur de la colonne.", null: true, extras: [:parent]

    def value(parent:)
      object.value(parent)
    end
  end
end
