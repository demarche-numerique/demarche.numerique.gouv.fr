# frozen_string_literal: true

module Types::Champs
  class RNFChampType < Types::BaseObject
    implements Types::ChampType

    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      Le numéro RNF (colonne principale, `TextColumn`) ; l’adresse de la fondation : le code postal (`-$.postal_code`) et
      la commune (`-$.city_name`) en `TextColumn`, le code du département (`-$.department_code`) et le code de la région
      (`-$.region_code`) en `EnumColumn`, plus une colonne « Région » (`-$.region_name`, `EnumColumn`), conservée pour
      compatibilité, qui renvoie le nom de la région ; le titre de la fondation au répertoire national des fondations
      (`-$.title`, `TextColumn`).
    DESC

    class RNFType < Types::BaseObject
      field :id, String, null: false, method: :external_id
      field :title, String, null: true, method: :title
      field :address, Types::AddressType, null: true, method: :rnf_address
    end

    field :rnf, RNFType, null: true
    field :commune, Types::Champs::CommuneChampType::CommuneType, null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, null: true

    def rnf
      object if object.external_id.present?
    end
  end
end
