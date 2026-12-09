# frozen_string_literal: true

module Types
  class DossierType < Types::BaseObject
    class DossierState < Types::BaseEnum
      description "État d’un dossier."

      Dossier.aasm.states.reject { |state| state.name == :brouillon }.each do |state|
        value(state.name.to_s, Dossier.human_attribute_name("state.#{state.name}"), value: state.name.to_s)
      end
    end

    class ConnectionUsager < Types::BaseEnum
      description "Mode de connexion de l’usager à son compte."

      value(:france_connect, "Connexion via FranceConnect", value: :france_connect)
      value(:password, "Connexion via mot de passe", value: :password)
      value(:deleted, "Compte supprimé", value: :deleted)
    end

    description "Dossier déposé sur une démarche."

    global_id_field :id, description: "Identifiant du dossier."
    field :number, Int, "Numéro du dossier.", null: false, method: :id
    field :state, DossierState, "État du dossier.", null: false

    field :demarche, Types::DemarcheDescriptorType, "Démarche du dossier, dans la révision sur laquelle il est déposé.", null: false, method: :revision

    field :date_depot, GraphQL::Types::ISO8601DateTime, "Date de dépôt.", null: false, method: :depose_at
    field :date_passage_en_construction, GraphQL::Types::ISO8601DateTime, "Date du dernier passage en construction.", null: false, method: :en_construction_at
    field :date_passage_en_instruction, GraphQL::Types::ISO8601DateTime, "Date du dernier passage en instruction.", null: true, method: :en_instruction_at
    field :date_traitement, GraphQL::Types::ISO8601DateTime, "Date du dernier traitement.", null: true, method: :processed_at
    field :date_derniere_modification, GraphQL::Types::ISO8601DateTime, "Date de la dernière modification.", null: false, method: :updated_at

    field :date_derniere_modification_champs, GraphQL::Types::ISO8601DateTime, "Date de la dernière modification des champs par un usager.", null: false
    field :date_derniere_modification_annotations, GraphQL::Types::ISO8601DateTime, "Date de la dernière modification des annotations.", null: false
    field :date_derniere_modification_champs_par_instructeur, GraphQL::Types::ISO8601DateTime, "Date de la dernière modification des champs par un instructeur.", null: true

    field :date_suppression_par_usager, GraphQL::Types::ISO8601DateTime, "Date de la suppression par l’usager.", null: true, method: :hidden_by_user_at
    field :date_suppression_par_administration, GraphQL::Types::ISO8601DateTime, "Date de la suppression par l’administration.", null: true, method: :hidden_by_administration_at
    field :date_expiration, GraphQL::Types::ISO8601DateTime, "Date d’expiration.", null: true

    field :date_derniere_correction_en_attente, GraphQL::Types::ISO8601DateTime, "Date de la dernière demande de correction qui n’a pas encore été traitée par l’usager.", null: true

    field :date_accuse_lecture_agreement, GraphQL::Types::ISO8601DateTime, "Date à laquelle l’usager a pris connaissance de la décision. Null si l’accusé de lecture n’est pas activé sur la démarche ou si l’usager n’a pas encore pris connaissance de la décision.", null: true, method: :accuse_lecture_agreement_at

    field :datePrevisionnelleDecisionSVASVR, GraphQL::Types::ISO8601Date, "Date prévisionnelle de décision automatique par le SVA/SVR.", null: true, method: :sva_svr_decision_on, camelize: false
    field :dateTraitementSVASVR, GraphQL::Types::ISO8601DateTime, "Date du traitement automatique par le SVA/SVR.", null: true, method: :sva_svr_decision_triggered_at, camelize: false

    field :archived, Boolean, "Le dossier est-il archivé par les instructeurs ?", null: false
    field :prefilled, Boolean, "Le dossier a-t-il été créé par un lien de préremplissage ?", null: false, method: :prefilled?

    field :connection_usager, ConnectionUsager, "Mode de connexion de l’usager à son compte.", null: false

    field :motivation, String, "Motivation de la décision (acceptation, refus ou classement sans suite).", null: true
    field :motivation_attachment, Types::File, "Justificatif joint à la décision.", null: true, extensions: [
      { Extensions::Attachment => { attachment: :justificatif_motivation } },
    ]

    field :pdf, Types::File, "Dossier au format PDF. L’URL expire au bout d’une heure.", null: true
    field :geojson, Types::File, "Données cartographiques du dossier au format GeoJSON. L’URL expire au bout d’une heure.", null: true
    field :attestation, Types::File, "Attestation de la décision au format PDF, si la démarche en délivre une.", null: true

    field :usager, Types::ProfileType, "Profil de l’usager qui a déposé le dossier.", null: false

    field :groupe_instructeur, Types::GroupeInstructeurType, "Groupe instructeur auquel le dossier est affecté.", null: false
    field :revision, Types::RevisionType, null: false, deprecation_reason: 'Utilisez le champ `demarche.revision` à la place.'

    field :demandeur, Types::DemandeurType, "Personne physique ou morale pour laquelle le dossier est déposé, selon la démarche.", null: false
    field :prenom_mandataire, String, "Prénom du mandataire, pour un dossier déposé par un tiers.", null: true, method: :mandataire_first_name
    field :nom_mandataire, String, "Nom du mandataire, pour un dossier déposé par un tiers.", null: true, method: :mandataire_last_name
    field :depose_par_un_tiers, Boolean, "Le dossier a-t-il été déposé par un tiers pour le compte du demandeur ?", method: :for_tiers

    field :instructeurs, [Types::ProfileType], "Instructeurs qui suivent le dossier.", null: false

    field :messages, [Types::MessageType], "Messages de la messagerie du dossier, du plus ancien au plus récent.", null: false do
      argument :id, ID, "Ne renvoie que le message portant cet identifiant.", required: false
    end
    field :avis, [Types::AvisType], "Avis demandés sur le dossier.", null: false do
      argument :id, ID, "Ne renvoie que l’avis portant cet identifiant.", required: false
    end
    field :champs, [Types::ChampType], "Champs remplis par l’usager, hors champs masqués par une condition.", null: false do
      argument :id, ID, "Ne renvoie que le champ portant cet identifiant, même s’il est masqué par une condition.", required: false
    end
    field :annotations, [Types::ChampType], "Annotations privées remplies par les instructeurs, hors annotations masquées par une condition.", null: false do
      argument :id, ID, "Ne renvoie que l’annotation portant cet identifiant, même si elle est masquée par une condition.", required: false
    end
    field :traitements, [Types::TraitementType], "Historique des changements d’état du dossier.", null: false
    field :assignments, [Types::DossierAssignmentType], "Historique des affectations du dossier à un groupe instructeur.", null: false do
      argument :mode, Types::DossierAssignmentType::DossierAssignmentMode, "Ne retourne que les affectations de ce type.", required: false
    end
    field :labels, [Types::LabelType], "Labels associés au dossier.", null: false

    def state
      object.state
    end

    def date_expiration
      if !object.en_instruction?
        object.expired_at
      end
    end

    def date_derniere_correction_en_attente
      dataloader.with(Sources::Association, :pending_correction).load(object).then { _1&.created_at }
    end

    def date_derniere_modification_champs
      object.last_champ_updated_at || object.created_at
    end

    def date_derniere_modification_champs_par_instructeur
      object.last_champ_instructeur_updated_at
    end

    def date_derniere_modification_annotations
      object.last_champ_private_updated_at || object.created_at
    end

    def connection_usager
      if object.user_deleted?
        :deleted
      elsif object.user_from_france_connect?
        :france_connect
      else
        :password
      end
    end

    def usager
      if object.user_deleted?
        { email: object.user_email_for(:display), id: '<deleted>' }
      else
        object.user
      end
    end

    def groupe_instructeur
      dataloader.with(Sources::Association, groupe_instructeur: [:procedure]).load(object)
    end

    def demandeur
      if object.revision.procedure.for_individual
        dataloader.with(Sources::Association, :individual).load(object)
      else
        dataloader.with(Sources::Association, :etablissement).load(object) ||
          dataloader.with(Sources::Association, :demandeur_siret).load(object)&.then { Etablissement.new(siret: it.siret) }
      end
    end

    def instructeurs
      dataloader.with(Sources::Association, :followers_instructeurs).load(object)
    end

    def traitements
      dataloader.with(Sources::Association, :traitements).load(object)
    end

    def assignments(mode: nil)
      records = dataloader.with(Sources::Association, :dossier_assignments).load(object)
      mode.present? ? records.filter { it.mode == mode } : records
    end

    def messages(id: nil)
      records = dataloader.with(Sources::Association, commentaires_chronological: [:instructeur, :expert]).load(object)
      if id.present?
        find_record_by_typed_id(records, id)
      else
        records
      end
    end

    def avis(id: nil)
      records = dataloader.with(Sources::Association, avis: [:expert, :claimant]).load(object)
      if id.present?
        find_record_by_typed_id(records, id)
      else
        records
      end
    end

    def champs(id: nil)
      if id.present?
        find_record_by_typed_id(object.public_root_champs, id, attribute: :stable_id)
      else
        object.public_root_champs.filter(&:visible?)
      end
    end

    def annotations(id: nil)
      if id.present?
        find_record_by_typed_id(object.private_root_champs, id, attribute: :stable_id)
      else
        object.private_root_champs.filter(&:visible?)
      end
    end

    def pdf
      sgid = object.to_sgid(expires_in: 1.hour, for: 'api_v2')
      {
        filename: "dossier-#{object.id}.pdf",
        content_type: 'application/pdf',
        url: Rails.application.routes.url_helpers.api_v2_dossier_pdf_url(id: sgid, host: Current.host),
        byte_size: 0,
        byte_size_big_int: '0',
        checksum: '',
        created_at: Time.zone.now,
      }
    end

    def geojson
      sgid = object.to_sgid(expires_in: 1.hour, for: 'api_v2')
      {
        filename: "dossier-#{object.id}-features.json",
        content_type: 'application/json',
        url: Rails.application.routes.url_helpers.api_v2_dossier_geojson_url(id: sgid, host: Current.host),
        byte_size: 0,
        byte_size_big_int: '0',
        checksum: '',
        created_at: Time.zone.now,
      }
    end

    def attestation
      if object.termine? && (object.attestation_acceptation_template&.activated? || object.attestation_refus_template&.activated?)
        attestation = dataloader.with(Sources::Association, attestation: { pdf_attachment: :blob }).load(object)
        attestation&.pdf
      end
    end

    def labels
      dataloader.with(Sources::Association, :labels).load(object)
    end

    def self.authorized?(object, context)
      context.authorized_demarche?(object.revision.procedure)
    end

    private

    def find_record_by_typed_id(records, id, attribute: :id)
      record_id = ApplicationRecord.id_from_typed_id(id).to_s
      record = records.find { _1.public_send(attribute).to_s == record_id }
      record ? [record] : []
    end
  end
end
