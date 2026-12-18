# frozen_string_literal: true

module Types::Champs::Descriptor
  class CheckboxChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:checkbox]} ». Sa valeur se lit avec le fragment `CheckboxChamp`."
    implements Types::ChampDescriptorType
  end
end
