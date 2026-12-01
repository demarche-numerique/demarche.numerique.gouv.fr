# frozen_string_literal: true

module Types::Champs
  class SiretChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:siret]} »."
    implements Types::ChampType

    field :etablissement, Types::PersonneMoraleType, "Établissement correspondant au numéro SIRET saisi. Nul tant que l’établissement n’a pas été trouvé.", null: true

    def etablissement
      dataloader.with(Sources::Association, :etablissement).load(object)
    end
  end
end
