# frozen_string_literal: true

module Types
  class GeoJSON < Types::BaseObject
    description "Géométrie GeoJSON."

    class CoordinatesType < Types::BaseScalar
      description "Coordonnées GeoJSON : tableaux imbriqués de longitudes et latitudes, selon le type de géométrie."

      def self.coerce_result(ruby_value, context)
        ruby_value
      end
    end

    field :type, String, "Type de géométrie GeoJSON (`Point`, `LineString`, `Polygon`…).", null: false
    field :coordinates, CoordinatesType, "Coordonnées de la géométrie.", null: false

    class GeometryType < Types::BaseObject
      graphql_name "GeoJSONGeometry"
      description "Géométrie GeoJSON d’une zone."

      field :type, String, "Type de géométrie GeoJSON (`Point`, `LineString`, `Polygon`…).", null: false
      field :coordinates, CoordinatesType, "Coordonnées de la géométrie.", null: false
    end

    class FeaturePropertiesType < Types::BaseObject
      graphql_name "GeoJSONFeatureProperties"
      description "Propriétés d’une zone GeoJSON."

      field :description, String, "Description de la zone, saisie par l’usager le cas échéant.", null: true
    end

    class FeatureType < Types::BaseObject
      graphql_name "GeoJSONFeature"
      description "Zone géographique au format GeoJSON (Feature)."

      field :geometry, Types::GeoJSON::GeometryType, "Géométrie de la zone.", null: false
      field :properties, Types::GeoJSON::FeaturePropertiesType, "Propriétés de la zone.", null: false
    end
  end
end
