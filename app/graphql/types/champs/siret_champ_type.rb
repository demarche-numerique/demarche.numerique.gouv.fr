# frozen_string_literal: true

module Types::Champs
  class SiretChampType < Types::BaseObject
    implements Types::ChampType

    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      Le numéro SIRET (colonne principale, `TextColumn`) ; l’entreprise : sa raison sociale
      (`-$.entreprise_raison_sociale`), son SIREN (`-$.entreprise_siren`), son nom commercial
      (`-$.entreprise_nom_commercial`) et sa forme juridique (`-$.entreprise_forme_juridique`) en `TextColumn`, sa date de
      création (`-$.entreprise_date_creation`, `DateColumn`), ses libellés NAF (`-$.libelle_naf`) et NAF 2025
      (`-$.libelle_naf_2025`) en `TextColumn` ; l’adresse de l’établissement : le code postal (`-$.postal_code`) et la
      commune (`-$.city_name`) en `TextColumn`, le code du département (`-$.department_code`) et le code de la région
      (`-$.region_code`) en `EnumColumn`. Une autre colonne « Région » (`-$.region_name`, `EnumColumn`), conservée pour
      compatibilité, renvoie le nom de la région.
    DESC

    field :etablissement, Types::PersonneMoraleType, null: true

    def etablissement
      dataloader.with(Sources::Association, :etablissement).load(object)
    end
  end
end
