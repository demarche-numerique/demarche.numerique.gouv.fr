# frozen_string_literal: true

module Types::Champs::Descriptor
  class LinkedDropDownListChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:linked_drop_down_list]} ». Sa valeur se lit avec le fragment `LinkedDropDownListChamp`."
    implements Types::ChampDescriptorType

    field :options, [String], "Options proposées, dans leur format brut : chaque option du premier menu est encadrée par `--` (ex : `--Fromage--`) et suivie de ses options du second menu.", null: true

    def options
      object.drop_down_options
    end
  end
end
