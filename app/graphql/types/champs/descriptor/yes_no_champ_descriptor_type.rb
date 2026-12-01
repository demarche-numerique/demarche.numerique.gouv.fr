# frozen_string_literal: true

module Types::Champs::Descriptor
  class YesNoChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Oui/Non ». Sa valeur se lit dans un `YesNoChamp`."
    implements Types::ChampDescriptorType
  end
end
