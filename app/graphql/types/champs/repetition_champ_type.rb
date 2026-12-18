# frozen_string_literal: true

module Types::Champs
  class RepetitionChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:repetition]} » : une liste de lignes qui contiennent chacune les mêmes champs."
    implements Types::ChampType

    class Row < Types::BaseObject
      description "Ligne d’un bloc répétable."

      global_id_field :id, description: "Identifiant de la ligne."
      field :champs, [Types::ChampType], "Champs de la ligne, hors champs masqués par une condition.", null: false
    end

    field :champs, [Types::ChampType], null: false, deprecation_reason: 'Utilisez le champ `rows` à la place.'
    field :rows, [Row], "Lignes du bloc.", null: false

    def champs
      object.rows.flat_map { it.flat_children.filter(&:visible?) }
    end

    def rows
      object.rows.map do |row|
        {
          id: GraphQL::Schema::UniqueWithinType.encode('Row', row.id),
          champs: row.flat_children.filter(&:visible?),
        }
      end
    end
  end
end
