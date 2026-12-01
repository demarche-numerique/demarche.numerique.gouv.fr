# frozen_string_literal: true

module Types::Champs
  class MultipleDropDownListChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:multiple_drop_down_list]} »."
    implements Types::ChampType

    field :values, [String], "Options choisies.", null: false, method: :selected_options
  end
end
