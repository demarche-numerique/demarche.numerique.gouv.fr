# frozen_string_literal: true

module Types::Champs
  class CarteChampType < Types::BaseObject
    description "Champ « Carte » : zones dessinées ou sélectionnées sur une carte."
    implements Types::ChampType

    field :geo_areas, [Types::GeoAreaType], "Zones du champ : tracés de l’usager, parcelles cadastrales, îlots RPG.", null: false

    def geo_areas
      dataloader.with(Sources::Association, :geo_areas).load(object)
    end
  end
end
