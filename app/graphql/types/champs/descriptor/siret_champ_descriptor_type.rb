# frozen_string_literal: true

module Types::Champs::Descriptor
  class SiretChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:siret]} ». Sa valeur se lit avec le fragment `SiretChamp`."
    implements Types::ChampDescriptorType
  end
end
