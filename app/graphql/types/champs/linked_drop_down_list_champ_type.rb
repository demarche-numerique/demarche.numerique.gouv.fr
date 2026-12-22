# frozen_string_literal: true

module Types::Champs
  class LinkedDropDownListChampType < Types::BaseObject
    implements Types::ChampType

    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      La valeur complète « primaire / secondaire » (`.value`, `TextColumn`), la valeur primaire (`.primary`) et la
      valeur secondaire (`.secondary`) en `EnumColumn`. Ce champ n’a pas de colonne principale sans suffixe.
    DESC

    field :primary_value, String, null: true
    field :secondary_value, String, null: true
  end
end
