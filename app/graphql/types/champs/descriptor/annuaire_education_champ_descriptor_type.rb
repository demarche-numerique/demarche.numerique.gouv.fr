# frozen_string_literal: true

module Types::Champs::Descriptor
  class AnnuaireEducationChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:annuaire_education]} ». Sa valeur se lit avec le fragment `TextChamp`."
    implements Types::ChampDescriptorType
  end
end
