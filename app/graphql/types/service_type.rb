# frozen_string_literal: true

module Types
  class ServiceType < Types::BaseObject
    class TypeOrganisme < Types::BaseEnum
      Service.type_organismes.each do |symbol_name, string_name|
        value(string_name, I18n.t(symbol_name, scope: [:type_organisme]), value: symbol_name)
      end
    end

    global_id_field :id

    field :nom, String, "nom du service qui met en oeuvre la démarche", null: false
    field :type_organisme, TypeOrganisme, "type d’organisme qui met en oeuvre la démarche", null: false
    field :organisme, String, "nom de l’organisme qui met en oeuvre la démarche", null: false
    field :siret, String, "n° siret du service qui met en oeuvre la démarche", null: true
    field :departement, String, "département où se situe le service qui met en oeuvre la démarche", null: true
    field :etablissement_adresse, String, "adresse de l’établissement du service, issue d’API Entreprise", null: true
    field :etablissement_code_insee_commune, String, "code INSEE de la commune de l’établissement du service, issu d’API Entreprise", null: true
    field :etablissement_latitude, Float, "latitude de l’établissement du service, géocodée à partir de son adresse", null: true, method: :etablissement_lat
    field :etablissement_longitude, Float, "longitude de l’établissement du service, géocodée à partir de son adresse", null: true, method: :etablissement_lng

    def etablissement_adresse = object.etablissement_infos&.dig('adresse').presence

    def etablissement_code_insee_commune = object.etablissement_infos&.dig('code_insee_localite').presence
  end
end
