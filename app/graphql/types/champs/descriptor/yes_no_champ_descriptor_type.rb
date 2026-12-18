# frozen_string_literal: true

module Types::Champs::Descriptor
  class YesNoChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:yes_no]} ». Sa valeur se lit avec le fragment `YesNoChamp`."
    implements Types::ChampDescriptorType
  end
end
