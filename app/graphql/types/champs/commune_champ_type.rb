# frozen_string_literal: true

module Types::Champs
  class CommuneChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:communes]} »."
    implements Types::ChampType

    class CommuneType < Types::BaseObject
      description "Commune française."
      field :name, String, "Nom de la commune.", null: false
      field :code, String, "Code INSEE de la commune.", null: false
      field :postal_code, String, "Code postal de la commune.", null: true
    end

    field :commune, CommuneType, "Commune choisie.", null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, "Département de la commune.", null: true

    def commune
      object if object.code?
    end

    def departement
      object.departement if object.departement?
    end
  end
end
