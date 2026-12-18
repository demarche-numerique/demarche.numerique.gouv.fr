# frozen_string_literal: true

module Types
  module GeoAreaType
    include Types::BaseInterface

    description "Zone géographique d’un champ « #{Types::TypeDeChampLabel[:carte]} »."

    class GeoAreaSource < Types::BaseEnum
      description "Origine d’une zone géographique."

      GeoArea.sources.each do |symbol_name, string_name|
        value(string_name,
          I18n.t(symbol_name, scope: [:activerecord, :attributes, :geo_area, :source]),
          value: symbol_name)
      end
    end

    global_id_field :id, description: "Identifiant de la zone."
    field :source, GeoAreaSource, "Origine de la zone.", null: false
    field :geometry, Types::GeoJSON, "Géométrie de la zone (GeoJSON).", null: false
    field :description, String, "Description de la zone, saisie par l’usager le cas échéant.", null: true

    definition_methods do
      def resolve_type(object, context)
        case object.source
        when GeoArea.sources.fetch(:cadastre)
          Types::GeoAreas::ParcelleCadastraleType
        when GeoArea.sources.fetch(:selection_utilisateur)
          Types::GeoAreas::SelectionUtilisateurType
        when GeoArea.sources.fetch(:rpg)
          Types::GeoAreas::RpgType
        end
      end
    end
  end
end
