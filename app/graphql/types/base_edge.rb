# frozen_string_literal: true

module Types
  class BaseEdge < GraphQL::Types::Relay::BaseEdge
    description "Élément d’une liste paginée, avec son curseur."

    field :cursor, String, "Curseur de cet élément, à passer à `after` ou `before`.", null: false

    def self.node_type(node_type = nil, **)
      super.tap { get_field("node").description = "L’élément." if node_type }
    end
  end
end
