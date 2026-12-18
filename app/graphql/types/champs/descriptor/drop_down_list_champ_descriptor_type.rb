# frozen_string_literal: true

module Types::Champs::Descriptor
  class DropDownListChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:drop_down_list]} ». Sa valeur se lit avec le fragment `DropDownListChamp`."
    implements Types::ChampDescriptorType

    field :options, [String], "Options proposées. Vide pour une liste configurée en mode avancé (référentiel).", null: true
    field :other_option, Boolean, "L’option « Autre » est-elle proposée ?", null: true

    def other_option
      object.drop_down_other?
    end

    def options
      if object.drop_down_advanced?
        # referntiel can contain dosens of thousands of values, we don't want to expose them all
        []
      else
        object.drop_down_options
      end
    end
  end
end
