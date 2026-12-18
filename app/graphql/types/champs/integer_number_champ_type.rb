# frozen_string_literal: true

module Types::Champs
  class IntegerNumberChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:integer_number]} »."
    implements Types::ChampType

    field :value, GraphQL::Types::BigInt, "Nombre saisi.", null: true

    def value
      object.value.presence&.to_i
    end
  end
end
