# frozen_string_literal: true

module Types::Champs
  class AddressChampType < Types::BaseObject
    implements Types::ChampType

    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      Les composants de l’adresse : l’adresse complète (colonne principale, `TextColumn`), le code postal
      (`-$.postal_code`) et la commune (`-$.city_name`) en `TextColumn`, le code du département (`-$.department_code`) et
      le code de la région (`-$.region_code`) en `EnumColumn`. Une autre colonne « Région » (`-$.region_name`,
      `EnumColumn`), conservée pour compatibilité, renvoie le nom de la région.
    DESC

    field :address, Types::AddressType, null: true
    field :commune, Types::Champs::CommuneChampType::CommuneType, null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, null: true

    def address
      if object.full_address?
        object.address
          .merge(
            'city_code' => object.commune&.fetch(:code) || '',
            'type' => object.address.fetch('type', 'housenumber')
          )
      end
    end
  end
end
