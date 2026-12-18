# frozen_string_literal: true

module Types::Champs::Descriptor
  class DepartementChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:departements]} ». Sa valeur se lit avec le fragment `DepartementChamp`."
    implements Types::ChampDescriptorType

    field :options, [Types::Champs::DepartementChampType::DepartementType], "Liste des départements.", null: true

    def options
      APIGeoService.departements
    end
  end
end
