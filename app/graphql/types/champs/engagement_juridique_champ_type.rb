# frozen_string_literal: true

module Types::Champs
  class EngagementJuridiqueChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:engagement_juridique]} » (numéro d’engagement juridique Chorus)."
    implements Types::ChampType

    class EngagementJuridiqueType < Types::BaseObject
      description "Engagement juridique Chorus."

      field :montant_engage, String, "Non disponible : vaut toujours `NotYetImplemented`.", null: true
      field :montant_paye, String, "Non disponible : vaut toujours `NotYetImplemented`.", null: true

      def numero
        object.value
      end

      def montant_engage
        "NotYetImplemented"
      end

      def montant_paye
        "NotYetImplemented"
      end
    end

    field :engagement_juridique, EngagementJuridiqueType, "Engagement juridique saisi.", null: true

    def engagement_juridique
      object if object.value.present?
    end
  end
end
