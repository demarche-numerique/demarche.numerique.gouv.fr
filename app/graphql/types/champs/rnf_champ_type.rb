# frozen_string_literal: true

module Types::Champs
  class RNFChampType < Types::BaseObject
    description "Champ « RNF » : numéro d’une fondation au Répertoire national des fondations."
    implements Types::ChampType

    class RNFType < Types::BaseObject
      description "Fondation inscrite au Répertoire national des fondations."

      field :id, String, "Numéro RNF de la fondation.", null: false, method: :external_id
      field :title, String, "Nom de la fondation.", null: true, method: :title
      field :address, Types::AddressType, "Adresse de la fondation.", null: true, method: :rnf_address
    end

    field :rnf, RNFType, "Fondation saisie. Nulle si aucun numéro n’est saisi. Si la fondation n’a pas été trouvée, ou si le répertoire était indisponible lors de la saisie, `title` et `address` sont nuls.", null: true
    field :commune, Types::Champs::CommuneChampType::CommuneType, "Commune de l’adresse de la fondation.", null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, "Département de l’adresse de la fondation.", null: true

    def rnf
      object if object.external_id.present?
    end
  end
end
