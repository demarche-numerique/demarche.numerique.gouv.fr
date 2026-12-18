# frozen_string_literal: true

module Types::Champs::Descriptor
  class DatetimeChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:datetime]} ». Sa valeur se lit avec le fragment `DatetimeChamp`."
    implements Types::ChampDescriptorType
  end
end
