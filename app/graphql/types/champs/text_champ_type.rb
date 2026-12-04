# frozen_string_literal: true

module Types::Champs
  class TextChampType < Types::BaseObject
    description "Champ dont la valeur est un texte. Les champs sans type dédié (adresse électronique, téléphone, texte long, IBAN…) sont aussi renvoyés comme `TextChamp`."
    implements Types::ChampType

    field :value, String, "Valeur du champ.", null: true
  end
end
