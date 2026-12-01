# frozen_string_literal: true

module Mutations
  class DossierModifierAnnotationDropDownList < Mutations::DossierModifierAnnotation
    description "Modifier l’annotation au format choix simple."

    argument :value, GraphQL::Types::String, "Nouvelle valeur de l’annotation.", required: true

    def resolve(dossier:, annotation_id:, instructeur:, value:)
      resolve_with_type(dossier:, annotation_id:, instructeur:, value:)
    end

    private

    def input_type
      :drop_down_list
    end
  end
end
