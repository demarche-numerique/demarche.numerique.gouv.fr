# frozen_string_literal: true

module Types::Champs
  class EpciChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:epci]} » (établissement public de coopération intercommunale)."
    implements Types::ChampType

    class EpciType < Types::BaseObject
      description "Établissement public de coopération intercommunale."

      field :name, String, "Nom de l’EPCI.", null: false
      field :code, String, "Numéro SIREN de l’EPCI.", null: false
    end

    field :epci, EpciType, "EPCI choisi.", null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, "Département choisi pour trouver l’EPCI.", null: true

    def epci
      object if object.external_id.present?
    end

    def departement
      if object.departement?
        object.departement
      end
    end
  end
end
