# frozen_string_literal: true

module Types::Champs
  class RNAChampType < Types::BaseObject
    description "Champ « RNA » : numéro d’une association au Répertoire national des associations."
    implements Types::ChampType

    class RNAType < Types::BaseObject
      description "Association inscrite au Répertoire national des associations."

      field :id, String, "Numéro RNA de l’association (ex : W751234567).", null: false, method: :value
      field :title, String, "Nom de l’association.", null: true, method: :title
      field :address, Types::AddressType, "Adresse de l’association.", null: true, method: :rna_address
    end

    field :rna, RNAType, "Association trouvée. Nulle si le numéro saisi n’a pas été trouvé, ou si le répertoire était indisponible lors de la saisie.", null: true
    field :commune, Types::Champs::CommuneChampType::CommuneType, "Commune de l’adresse de l’association.", null: true
    field :departement, Types::Champs::DepartementChampType::DepartementType, "Département de l’adresse de l’association.", null: true

    def rna_id
      object.value
    end

    def rna
      object if object.data.present?
    end
  end
end
