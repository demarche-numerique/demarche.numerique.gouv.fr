# frozen_string_literal: true

module Types
  class PersonneMoraleType < Types::BaseObject
    description "Établissement pour lequel un dossier est déposé, identifié par son numéro SIRET. Ses données sont récupérées auprès des administrations (API Entreprise)."

    class EntrepriseType < Types::BaseObject
      description "Entreprise dont relève l’établissement."

      class EffectifType < Types::BaseObject
        description "Effectif sur une période."

        field :periode, String, "Période : `MM/AAAA` pour un effectif mensuel, `AAAA` pour un effectif annuel.", null: false
        field :nb, Float, "Nombre de salariés.", null: false
      end

      class EntrepriseEtatAdministratifType < Types::BaseEnum
        description "État administratif d’une entreprise."

        value("Actif", "L’entreprise est en activité.", value: Etablissement.entreprise_etat_administratifs.fetch("actif"))
        value("Ferme", "L’entreprise a cessé son activité.", value: Etablissement.entreprise_etat_administratifs.fetch("fermé"))
      end

      field :siren, String, "Numéro SIREN de l’entreprise.", null: false
      field :nom_commercial, String, "Nom commercial. Vide s’il est inconnu.", null: false
      field :raison_sociale, String, "Raison sociale. Vide si elle est inconnue.", null: false
      field :siret_siege_social, String, "Numéro SIRET du siège social.", null: false
      field :inline_adresse, String, "Adresse de l’établissement, sur une ligne.", null: false

      field :capital_social, GraphQL::Types::BigInt, null: true, description: "Capital social de l’entreprise. Vaut -1 s’il est inconnu."
      field :numero_tva_intracommunautaire, String, "Numéro de TVA intracommunautaire.", null: true
      field :forme_juridique, String, "Libellé de la forme juridique.", null: true
      field :forme_juridique_code, String, "Code de la forme juridique (catégorie juridique de l’INSEE).", null: true
      field :code_effectif_entreprise, String, "Code INSEE de la tranche d’effectif de l’entreprise.", null: true
      field :effectif_mensuel, EffectifType, null: true, description: "Effectif pour un mois donné."
      field :effectif_annuel, EffectifType, null: true, description: "Effectif moyen sur une année."
      field :date_creation, GraphQL::Types::ISO8601Date, "Date de création de l’entreprise.", null: true
      field :etat_administratif, EntrepriseEtatAdministratifType, "État administratif de l’entreprise.", null: true
      field :nom, String, "Nom de l’entrepreneur, pour une entreprise individuelle.", null: true
      field :prenom, String, "Prénom de l’entrepreneur, pour une entreprise individuelle.", null: true
      field :attestation_sociale_attachment, Types::File, "Attestation de vigilance (URSSAF), si la démarche la récupère.", null: true, extensions: [
        { Extensions::Attachment => { attachment: :entreprise_attestation_sociale, root: :etablissement } },
      ]
      field :attestation_fiscale_attachment, Types::File, "Attestation de régularité fiscale (DGFiP), si la démarche la récupère.", null: true, extensions: [
        { Extensions::Attachment => { attachment: :entreprise_attestation_fiscale, root: :etablissement } },
      ]
      field :enseigne, String, "Enseigne de l’établissement.", null: true

      def enseigne
        object.enseigne || nil
      end

      def effectif_mensuel
        if object.effectif_mensuel?
          {
            periode: [object.effectif_mois, object.effectif_annee].join('/'),
            nb: object.effectif_mensuel,
          }
        end
      end

      def effectif_annuel
        if object.effectif_annuel?
          {
            periode: object.effectif_annuel_annee,
            nb: object.effectif_annuel,
          }
        end
      end

      def capital_social
        # capital_social is defined as a BigInt, so we can't return an empty string when value is unknown
        # 0 could appear to be a legitimate value, so a negative value helps to ensure the value is not known
        object.capital_social || '-1'
      end

      def nom_commercial
        object.nom_commercial || ''
      end

      def raison_sociale
        object.raison_sociale || ''
      end

      def code_effectif_entreprise
        # we need this in order to bypass Hashie::Dash deserialization issue on nil values
        object.code_effectif_entreprise
      end

      def etablissement
        object.etablissement
      end
    end

    class AssociationType < Types::BaseObject
      description "Association inscrite au Répertoire national des associations."

      field :rna, String, "Numéro RNA de l’association.", null: false
      field :titre, String, "Nom de l’association.", null: false
      field :objet, String, "Objet de l’association.", null: true
      field :date_creation, GraphQL::Types::ISO8601Date, "Date de création de l’association.", null: true
      field :date_declaration, GraphQL::Types::ISO8601Date, "Date de déclaration de l’association en préfecture.", null: true
      field :date_publication, GraphQL::Types::ISO8601Date, "Date de publication de la déclaration au Journal officiel.", null: true
    end

    implements Types::DemandeurType

    field :siret, String, "Numéro SIRET de l’établissement.", null: false
    field :siege_social, Boolean, "L’établissement est-il le siège social de l’entreprise ?", null: false
    field :libelle_naf, String, "Libellé de l’activité principale (nomenclature NAF rév. 2).", null: false
    field :address, Types::AddressType, "Adresse de l’établissement.", null: false

    field :naf, String, "Code de l’activité principale (nomenclature NAF rév. 2).", null: true # see: https://sentry.io/organizations/demarches-simplifiees/issues/2839832517/activity/?environment=production&project=1429550&query=is%3Aunresolved&referrer=issue-stream#
    field :naf_2025, String, "Code de l’activité principale (nomenclature NAF 2025).", null: true
    field :libelle_naf_2025, String, "Libellé de l’activité principale (nomenclature NAF 2025).", null: true

    field :entreprise, EntrepriseType, "Entreprise dont relève l’établissement.", null: true
    field :association, AssociationType, "Association, si l’établissement en est une.", null: true

    field :adresse, String, null: false, deprecation_reason: "Utilisez le champ `address.label` à la place."
    field :code_postal, String, null: false, deprecation_reason: "Utilisez le champ `address.postalCode` à la place."
    field :localite, String, null: false, deprecation_reason: "Utilisez le champ `address.cityName` à la place."
    field :code_insee_localite, String, null: false, deprecation_reason: "Utilisez le champ `address.cityCode` à la place."

    field :numero_voie, String, null: true, deprecation_reason: "Utilisez le champ `address.streetNumber` à la place."
    field :type_voie, String, null: true, deprecation_reason: "Utilisez le champ `address.streetAddress` à la place."
    field :nom_voie, String, null: true, deprecation_reason: "Utilisez le champ `address.streetName` à la place."
    field :complement_adresse, String, null: true, deprecation_reason: "Utilisez le champ `address` à la place."

    def address
      address = dataloader.with(Sources::Association, :champ_data).load(object)&.value_json
      if address.blank? || !address.key?("departement_code")
        address = APIGeoService.parse_etablissement_address(object)
      end
      address
        .merge(label: object.adresse, type: "housenumber")
        .with_indifferent_access
    end

    def entreprise
      if object.entreprise_siren.present?
        object.entreprise
      end
    end

    def association
      if object.association?
        {
          rna: object.association_rna,
          titre: object.association_titre,
          objet: object.association_objet,
          date_creation: object.association_date_creation,
          date_declaration: object.association_date_declaration,
          date_publication: object.association_date_publication,
        }
      end
    end
  end
end
