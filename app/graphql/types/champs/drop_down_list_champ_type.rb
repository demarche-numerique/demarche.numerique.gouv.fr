# frozen_string_literal: true

module Types::Champs
  class DropDownListChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:drop_down_list]} »."
    implements Types::ChampType

    field :value, String, "Option choisie, ou texte saisi par l’usager pour l’option « Autre ». Pour une liste configurée en mode avancé (référentiel), identifiant de la ligne choisie dans le référentiel.", null: true
  end
end
