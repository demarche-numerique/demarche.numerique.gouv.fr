# frozen_string_literal: true

module Types::GeoAreas
  class RpgType < Types::BaseObject
    description "Îlot du registre parcellaire graphique (RPG) sélectionné sur la carte."

    implements Types::GeoAreaType

    field :numero, String, "Numéro de l’îlot.", null: true
    field :surface, Float, "Surface de l’îlot, telle que fournie par le RPG.", null: true
    field :commune, String, "Code INSEE de la commune.", null: true
  end
end
