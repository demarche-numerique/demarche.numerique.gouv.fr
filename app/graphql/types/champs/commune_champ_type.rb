# frozen_string_literal: true

module Types::Champs
  class CommuneChampType < Types::BaseObject
    implements Types::ChampType

    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      Le code postal (`-$.postal_code`) et le nom de la commune (`-$.city_name`) en `TextColumn`, le code du département
      (`-$.department_code`) et le code de la région (`-$.region_code`) en `EnumColumn`, le code INSEE de la commune
      (`-$.city_code`, `TextColumn`). Trois colonnes sont conservées pour compatibilité, en `TextColumn` : le nom de la
      commune (colonne principale), son code postal (`-$.code_postal`) et le code de son département
      (`-$.code_departement`).
    DESC

    class CommuneType < Types::BaseObject
      field :name, String, "Le nom de la commune", null: false
      field :code, String, "Le code INSEE", null: false
      field :postal_code, String, "Le code postal", null: true
    end

    field :commune, CommuneType, null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, null: true

    def commune
      object if object.code?
    end

    def departement
      object.departement if object.departement?
    end
  end
end
