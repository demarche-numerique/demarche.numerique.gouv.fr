# frozen_string_literal: true

module Types::Columns
  class BooleanColumnType < Types::BaseObject
    description "Colonne dont la valeur est un booléen."

    implements Types::ColumnType

    field :value, Boolean, "Valeur de la colonne.", null: true, extras: [:parent]

    def value(parent:)
      object.value(parent)
    end
  end
end
