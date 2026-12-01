# frozen_string_literal: true

module Types::Champs
  class DecimalNumberChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:decimal_number]} »."
    implements Types::ChampType

    field :value, Float, "Nombre saisi.", null: true

    def value
      object.value.presence&.to_f
    end
  end
end
