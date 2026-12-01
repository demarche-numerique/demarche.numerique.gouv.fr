# frozen_string_literal: true

module Types::Champs::Descriptor
  class DateChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:date]} ». Sa valeur se lit avec le fragment `DateChamp`."
    implements Types::ChampDescriptorType

    field :birthdate, Boolean, "Le champ est-il une date de naissance ?", null: true

    def birthdate
      object.birthdate?
    end
  end
end
