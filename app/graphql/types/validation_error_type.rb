# frozen_string_literal: true

module Types
  class ValidationErrorType < Types::BaseObject
    description "Erreur de validation."

    field :message, String, "Description de l’erreur.", null: false

    def message
      object
    end
  end
end
