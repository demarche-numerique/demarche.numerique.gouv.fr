# frozen_string_literal: true

module Types
  class BaseConnection < GraphQL::Types::Relay::BaseConnection
    field :page_info, PageInfoType, "Informations de pagination.", null: false

    def self.edge_type(...)
      super(...)
      description("Liste paginée de `#{node_type.graphql_name}`.")
      get_field("edges").description = "Éléments de la page, avec leur curseur."
      get_field("nodes")&.description = "Éléments de la page."
    end
  end
end
