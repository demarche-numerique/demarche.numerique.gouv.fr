# frozen_string_literal: true

module Types::Champs
  class DecimalNumberChampType < Types::BaseObject
    description "Champ « Nombre décimal »."
    implements Types::ChampType

    field :value, Float, "Nombre saisi.", null: true

    def value
      object.value.presence&.to_f
    end
  end
end
