# frozen_string_literal: true

module Types::Champs::Descriptor
  class PaysChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:pays]} ». Sa valeur se lit avec le fragment `PaysChamp`."
    implements Types::ChampDescriptorType

    field :options, [Types::Champs::PaysChampType::PaysType], "Liste des pays.", null: true

    def options
      APIGeoService.countries
    end
  end
end
