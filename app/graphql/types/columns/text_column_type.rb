# frozen_string_literal: true

module Types::Columns
  class TextColumnType < Types::BaseObject
    description "Colonne dont la valeur est un texte."

    implements Types::ColumnType

    field :value, String, "Valeur de la colonne.", null: true, extras: [:parent]

    def value(parent:)
      object.value(parent)
    end
  end
end
