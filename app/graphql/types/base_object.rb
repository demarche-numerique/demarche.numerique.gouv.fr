# frozen_string_literal: true

module Types
  class BaseObject < GraphQL::Schema::Object
    field_class BaseField
    connection_type_class BaseConnection
    edge_type_class BaseEdge
  end
end
