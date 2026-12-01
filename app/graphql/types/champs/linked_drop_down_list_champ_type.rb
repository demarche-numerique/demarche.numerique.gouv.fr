# frozen_string_literal: true

module Types::Champs
  class LinkedDropDownListChampType < Types::BaseObject
    description "Champ « Deux menus déroulants liés » : le choix du premier menu détermine les options du second."
    implements Types::ChampType

    field :primary_value, String, "Option choisie dans le premier menu.", null: true
    field :secondary_value, String, "Option choisie dans le second menu.", null: true
  end
end
