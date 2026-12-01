# frozen_string_literal: true

module Types
  class AddressType < Types::BaseObject
    description "Adresse structurée, au format de la Base adresse nationale."

    class AddressTypeType < Types::BaseEnum
      description "Précision de l’adresse trouvée."

      value(:housenumber, "Numéro « à la plaque ».", value: "housenumber")
      value(:street, "Position « à la voie », placée approximativement au centre de celle-ci.", value: "street")
      value(:municipality, "Position « à la commune ».", value: "municipality")
      value(:locality, "Lieu-dit.", value: "locality")
    end

    field :label, String, "Libellé complet de l’adresse.", null: false
    field :type, AddressTypeType, "Précision de l’adresse trouvée.", null: false

    field :street_address, String, "Numéro éventuel et nom de voie ou lieu-dit.", null: true
    field :street_number, String, "Numéro, avec son indice de répétition éventuel (bis, ter, A, B).", null: true
    field :street_name, String, "Nom de voie ou lieu-dit.", null: true

    field :postal_code, String, "Code postal.", null: false
    field :city_name, String, "Nom de la commune.", null: false
    field :city_code, String, "Code INSEE de la commune.", null: false

    field :department_name, String, "Nom du département.", null: true
    field :department_code, String, "Code du département.", null: true

    field :region_name, String, "Nom de la région.", null: true
    field :region_code, String, "Code INSEE de la région.", null: true

    field :country_name, String, "Nom du pays.", null: true
    field :country_code, String, "Code ISO 3166-1 alpha-2 du pays.", null: true

    field :geometry, Types::GeoJSON, "Coordonnées géographiques (GeoJSON).", null: true

    def city_name
      APIGeoService.safely_normalize_city_name(
        object['department_code'],
        object['city_code'],
        object['city_name']
      )
    end

    def department_name
      if object['department_code'].present?
        APIGeoService.departement_name(object.fetch('department_code'))
      else
        object['department_name']
      end
    end

    def region_name
      if object['region_code'].present?
        APIGeoService.region_name(object.fetch('region_code'))
      else
        object['region_name']
      end
    end
  end
end
