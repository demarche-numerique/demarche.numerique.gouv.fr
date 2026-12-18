# frozen_string_literal: true

module Types::Champs::Descriptor
  class RepetitionChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:repetition]} ». Sa valeur se lit avec le fragment `RepetitionChamp`."
    implements Types::ChampDescriptorType

    field :champ_descriptors, [Types::ChampDescriptorType], "Description des champs d’un bloc répétable.", null: true, method: :flat_children
  end
end
