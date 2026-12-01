# frozen_string_literal: true

module Types::Champs
  class RegionChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:regions]} »."
    implements Types::ChampType

    class RegionType < Types::BaseObject
      description "Région française."

      field :name, String, "Nom de la région.", null: false
      field :code, String, "Code INSEE de la région, ou `99` pour « Etranger ».", null: false
    end

    field :region, RegionType, "Région choisie.", null: true

    def region
      object if object.external_id.present?
    end
  end
end
