# frozen_string_literal: true

module Types
  class ProfileType < Types::BaseObject
    description "Profil d’un utilisateur : usager, instructeur, expert ou administrateur."

    global_id_field :id, description: "Identifiant du profil."
    field :email, String, "Adresse électronique.", null: false
  end
end
