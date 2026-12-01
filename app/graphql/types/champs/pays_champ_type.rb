# frozen_string_literal: true

module Types::Champs
  class PaysChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:pays]} »."
    implements Types::ChampType

    class PaysType < Types::BaseObject
      description "Pays."

      field :name, String, "Nom du pays.", null: false
      field :code, String, "Code ISO 3166-1 alpha-2 du pays (ex : FR).", null: false
    end

    field :pays, PaysType, "Pays choisi.", null: true

    def pays
      object if object.external_id.present?
    end
  end
end
