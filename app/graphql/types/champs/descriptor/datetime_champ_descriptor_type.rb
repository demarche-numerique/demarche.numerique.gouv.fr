# frozen_string_literal: true

module Types::Champs::Descriptor
  class DatetimeChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:datetime]} ». Sa valeur se lit dans un `DatetimeChamp`."
    implements Types::ChampDescriptorType
  end
end
