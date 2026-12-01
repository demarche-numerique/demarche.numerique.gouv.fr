# frozen_string_literal: true

module Types::Champs::Descriptor
  class RegionChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:regions]} ». Sa valeur se lit avec le fragment `RegionChamp`."
    implements Types::ChampDescriptorType

    field :options, [Types::Champs::RegionChampType::RegionType], "Liste des régions.", null: true

    def options
      APIGeoService.regions
    end
  end
end
