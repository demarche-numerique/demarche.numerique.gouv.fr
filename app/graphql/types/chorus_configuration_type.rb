# frozen_string_literal: true

module Types
  class ChorusConfigurationType < Types::BaseObject
    description "Cadre budgétaire Chorus d’une démarche."

    field :centre_de_cout, String, "Code du centre de coût de la démarche.", null: true
    field :domaine_fonctionnel, String, "Code du domaine fonctionnel de la démarche.", null: true
    field :referentiel_de_programmation, String, "Code du référentiel de programmation de la démarche.", null: true

    def centre_de_cout
      object.centre_de_cout&.fetch("code") { '' }
    end

    def domaine_fonctionnel
      object.domaine_fonctionnel&.fetch("code") { '' }
    end

    def referentiel_de_programmation
      object.referentiel_de_programmation&.fetch("code") { '' }
    end
  end
end
