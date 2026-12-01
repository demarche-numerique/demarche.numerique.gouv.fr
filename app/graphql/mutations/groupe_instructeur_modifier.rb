# frozen_string_literal: true

module Mutations
  class GroupeInstructeurModifier < Mutations::BaseMutation
    description "Modifier un groupe instructeur."

    argument :groupe_instructeur_id, ID, "Identifiant du groupe instructeur.", required: true, loads: Types::GroupeInstructeurType
    argument :label, String, "Libellé du groupe instructeur.", required: false
    argument :closed, Boolean, "Le groupe instructeur est-il fermé ?", required: false

    field :groupe_instructeur, Types::GroupeInstructeurType, "Groupe instructeur modifié. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(groupe_instructeur:, label: nil, closed: nil)
      if groupe_instructeur.update({ label:, closed: }.compact)
        groupe_instructeur.procedure.toggle_routing

        # ugly hack to keep retro compatibility
        # do not judge
        groupe_instructeur.procedure.update_groupe_instructeur_routing_roules!

        { groupe_instructeur: }
      else
        { errors: groupe_instructeur.errors.full_messages }
      end
    end
  end
end
