# frozen_string_literal: true

module Types::Champs
  class DepartementChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:departements]} »."
    implements Types::ChampType

    class DepartementType < Types::BaseObject
      description "Département français."

      field :name, String, "Nom du département.", null: false
      field :code, String, "Code du département (ex : 75, 2A, 971), ou `99` pour « Etranger ».", null: false
    end

    field :departement, DepartementType, "Département choisi.", null: true

    def departement
      object if object.external_id.present?
    end
  end
end
