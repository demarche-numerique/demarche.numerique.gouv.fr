# frozen_string_literal: true

module Types::Champs
  class DropDownListChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:drop_down_list]} »."
    implements Types::ChampType

    field :value, String, "Option choisie, ou texte saisi par l’usager pour l’option « Autre ».", null: true
  end
end
