# frozen_string_literal: true

module Types::Champs::Descriptor
  class MultipleDropDownListChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:multiple_drop_down_list]} ». Sa valeur se lit avec le fragment `MultipleDropDownListChamp`."
    implements Types::ChampDescriptorType

    field :options, [String], "Options proposées.", null: true

    def options
      object.drop_down_options
    end
  end
end
