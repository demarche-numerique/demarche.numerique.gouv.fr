# frozen_string_literal: true

module Types::GeoAreas
  class ParcelleCadastraleType < Types::BaseObject
    description "Parcelle cadastrale sélectionnée sur la carte."

    implements Types::GeoAreaType

    field :numero, String, "Numéro de la parcelle dans sa section.", null: false
    field :section, String, "Section cadastrale.", null: false
    field :surface, String, "Surface de la parcelle, telle que fournie par le cadastre.", null: false
    field :prefixe, String, "Préfixe de la section (code de l’ancienne commune, ou `000`).", null: false
    field :commune, String, "Code INSEE de la commune.", null: false

    field :code_dep, String, null: false, deprecation_reason: 'Utilisez le champ `commune` à la place.'
    field :nom_com, String, null: false, deprecation_reason: 'Utilisez le champ `commune` à la place.'
    field :code_com, String, null: false, deprecation_reason: 'Utilisez le champ `commune` à la place.'
    field :code_arr, String, null: false, deprecation_reason: 'Utilisez le champ `prefixe` à la place.'
    field :feuille, Int, null: false, deprecation_reason: 'L’information n’est plus disponible.'
    field :surface_intersection, Float, null: false, deprecation_reason: 'L’information n’est plus disponible.'
    field :surface_parcelle, Float, null: false, deprecation_reason: 'Utilisez le champ `surface` à la place.'
  end
end
