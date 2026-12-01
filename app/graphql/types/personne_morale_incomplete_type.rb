# frozen_string_literal: true

module Types
  class PersonneMoraleIncompleteType < Types::BaseObject
    description "Établissement dont seul le numéro SIRET est connu : ses données n’ont pas encore été récupérées."

    implements Types::DemandeurType

    field :siret, String, "Numéro SIRET de l’établissement.", null: false
  end
end
