# frozen_string_literal: true

module Types
  # GraphQL::Types::Relay::PageInfo, described in French.
  class PageInfoType < GraphQL::Schema::Object
    graphql_name "PageInfo"
    description "Informations de pagination d’une liste."

    field :has_next_page, Boolean, "En paginant vers l’avant, reste-t-il des éléments ?", null: false
    field :has_previous_page, Boolean, "En paginant vers l’arrière, reste-t-il des éléments ?", null: false
    field :start_cursor, String, "Curseur du premier élément de la page, à passer à `before` pour paginer vers l’arrière.", null: true
    field :end_cursor, String, "Curseur du dernier élément de la page, à passer à `after` pour paginer vers l’avant.", null: true

    def self.default_relay? = true
    def self.default_broadcastable? = true
  end
end
