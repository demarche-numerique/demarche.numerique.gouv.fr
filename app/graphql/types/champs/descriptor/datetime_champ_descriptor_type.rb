# frozen_string_literal: true

module Types::Champs::Descriptor
  class DatetimeChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Date et heure ». Sa valeur se lit dans un `DatetimeChamp`."
    implements Types::ChampDescriptorType
  end
end
