# frozen_string_literal: true

module Types::Champs::Descriptor
  class PreRempliChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:pre_rempli]} ». Sa valeur se lit avec le fragment `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
