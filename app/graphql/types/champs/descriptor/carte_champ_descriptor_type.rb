# frozen_string_literal: true

module Types::Champs::Descriptor
  class CarteChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:carte]} ». Sa valeur se lit avec le fragment `CarteChamp`."
    implements Types::ChampDescriptorType
  end
end
