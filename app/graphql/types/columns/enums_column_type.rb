# frozen_string_literal: true

module Types::Columns
  class EnumsColumnType < Types::BaseObject
    description "Colonne dont la valeur est une liste d’options choisies parmi plusieurs."

    implements Types::ColumnType

    field :value, [String], "Valeur de la colonne.", null: true, extras: [:parent]

    def value(parent:)
      object.value(parent)
    end
  end
end
