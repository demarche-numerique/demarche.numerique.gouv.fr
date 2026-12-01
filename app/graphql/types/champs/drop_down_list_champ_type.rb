# frozen_string_literal: true

module Types::Champs
  class DropDownListChampType < Types::BaseObject
    description "Champ « Choix simple »."
    implements Types::ChampType

    field :value, String, "Option choisie, ou texte saisi par l’usager pour l’option « Autre ».", null: true
  end
end
