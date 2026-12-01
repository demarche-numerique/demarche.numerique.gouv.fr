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
  end
end
