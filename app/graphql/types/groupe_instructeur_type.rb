# frozen_string_literal: true

module Types
  class GroupeInstructeurType < Types::BaseObject
    description "Groupe instructeur d’une démarche."

    global_id_field :id, description: "Identifiant du groupe instructeur."
    field :number, Int, "Numéro du groupe instructeur.", null: false, method: :id
    field :label, String, "Libellé du groupe instructeur.", null: false
    field :instructeurs, [Types::ProfileType], "Instructeurs du groupe.", null: false
    field :closed, Boolean, "Le groupe instructeur est-il fermé ? Un groupe fermé ne reçoit plus de nouveaux dossiers.", null: false

    def instructeurs
      dataloader.with(Sources::Association, :instructeurs).load(object)
    end

    def self.authorized?(object, context)
      context.authorized_demarche?(object.procedure)
    end
  end
end
