# frozen_string_literal: true

module Types::Champs
  class MultipleDropDownListChampType < Types::BaseObject
    description "Champ « Choix multiple »."
    implements Types::ChampType

    field :values, [String], "Options choisies. Pour une liste configurée en mode avancé (référentiel), identifiants des lignes choisies dans le référentiel.", null: false, method: :selected_options
  end
end
