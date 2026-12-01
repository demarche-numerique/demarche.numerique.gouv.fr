# frozen_string_literal: true

module Types::Champs
  class CiviliteChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:civilite]} »."
    implements Types::ChampType

    field :value, Types::Civilite, "Civilité choisie.", null: true
  end
end
