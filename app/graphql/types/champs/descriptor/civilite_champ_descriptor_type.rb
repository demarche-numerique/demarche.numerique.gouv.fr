# frozen_string_literal: true

module Types::Champs::Descriptor
  class CiviliteChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:civilite]} ». Sa valeur se lit avec le fragment `CiviliteChamp`."
    implements Types::ChampDescriptorType
  end
end
