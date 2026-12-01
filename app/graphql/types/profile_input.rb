# frozen_string_literal: true

module Types
  class ProfileInput < Types::BaseInputObject
    description "Désigne un utilisateur par son adresse électronique ou par son identifiant (l’un ou l’autre)."

    one_of
    argument :email, String, "Adresse électronique.", required: false
    argument :id, ID, "Identifiant du profil.", required: false
  end
end
