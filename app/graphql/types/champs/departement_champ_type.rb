# frozen_string_literal: true

module Types::Champs
  class DepartementChampType < Types::BaseObject
    implements Types::ChampType

    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      Le code du département (`-$.department_code`) et le code de sa région (`-$.region_code`) en `EnumColumn`. La
      colonne principale (`EnumColumn`), conservée pour compatibilité, renvoie elle aussi le code du département.
    DESC

    class DepartementType < Types::BaseObject
      field :name, String, null: false
      field :code, String, null: false
    end

    field :departement, DepartementType, null: true

    def departement
      object if object.external_id.present?
    end
  end
end
