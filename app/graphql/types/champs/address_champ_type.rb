# frozen_string_literal: true

module Types::Champs
  class AddressChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:address]} »."
    implements Types::ChampType

    field :address, Types::AddressType, "Adresse structurée. Nulle si l’adresse saisie est incomplète : voie ou commune manquante, ou code postal pour une adresse hors de France.", null: true
    field :commune, Types::Champs::CommuneChampType::CommuneType, "Commune de l’adresse.", null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, "Département de l’adresse.", null: true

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
