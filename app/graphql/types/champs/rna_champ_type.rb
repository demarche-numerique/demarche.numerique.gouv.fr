# frozen_string_literal: true

module Types::Champs
  class RNAChampType < Types::BaseObject
    implements Types::ChampType

    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      Le numéro RNA (colonne principale, `TextColumn`) ; l’adresse de l’association : le code postal (`-$.postal_code`)
      et la commune (`-$.city_name`) en `TextColumn`, le code du département (`-$.department_code`) et le code de la
      région (`-$.region_code`) en `EnumColumn`, plus une colonne « Région » (`-$.region_name`, `EnumColumn`), conservée
      pour compatibilité, qui renvoie le nom de la région ; l’association, en `TextColumn` : son numéro RNA
      (`-$.association_rna`), son titre (`-$.association_titre`), son objet (`-$.association_objet`), ses dates de
      création (`-$.association_date_creation`), de déclaration (`-$.association_date_declaration`) et de publication
      (`-$.association_date_publication`), et son titre au répertoire national des associations (`-$.title`).
    DESC

    class RNAType < Types::BaseObject
      field :id, String, null: false, method: :value
      field :title, String, null: true, method: :title
      field :address, Types::AddressType, null: true, method: :rna_address
    end

    field :rna, RNAType, null: true
    field :commune, Types::Champs::CommuneChampType::CommuneType, null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, null: true

    def rna_id
      object.value
    end

    def rna
      object if object.data.present?
    end
  end
end
