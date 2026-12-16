# frozen_string_literal: true

module Types
  class ServiceType < Types::BaseObject
    description "Service qui met en œuvre une démarche."

    class TypeOrganisme < Types::BaseEnum
      description "Type d’organisme."

      Service.type_organismes.each do |symbol_name, string_name|
        value(string_name, I18n.t(symbol_name, scope: [:type_organisme]), value: symbol_name)
      end
    end

    global_id_field :id, description: "Identifiant du service."

    field :nom, String, "Nom du service.", null: false
    field :type_organisme, TypeOrganisme, "Type d’organisme du service.", null: false
    field :organisme, String, "Nom de l’organisme dont relève le service.", null: false
    field :siret, String, "Numéro SIRET du service.", null: true
    field :departement, String, "Département où se situe le service.", null: true
    field :etablissement_adresse, String, "Adresse de l’établissement du service, issue d’API Entreprise.", null: true
    field :etablissement_code_insee_commune, String, "Code INSEE de la commune de l’établissement du service, issu d’API Entreprise.", null: true
    field :etablissement_latitude, Float, "Latitude de l’établissement du service, géocodée à partir de son adresse.", null: true, method: :etablissement_lat
    field :etablissement_longitude, Float, "Longitude de l’établissement du service, géocodée à partir de son adresse.", null: true, method: :etablissement_lng

    def etablissement_adresse = object.etablissement_infos&.dig('adresse').presence

    def etablissement_code_insee_commune = object.etablissement_infos&.dig('code_insee_localite').presence
  end
end
