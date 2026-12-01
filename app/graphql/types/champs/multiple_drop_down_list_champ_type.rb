# frozen_string_literal: true

module Types::Champs
  class MultipleDropDownListChampType < Types::BaseObject
    description "Champ « Choix multiple »."
    implements Types::ChampType

    field :values, [String], "Options choisies.", null: false, method: :selected_options
  end
end
