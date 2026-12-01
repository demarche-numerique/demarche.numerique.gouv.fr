# frozen_string_literal: true

module Types
  class GroupeInstructeurWithDossiersType < GroupeInstructeurType
    description "Groupe instructeur d’une démarche, avec ses dossiers."

    field :dossiers, Types::DossierType.connection_type, "Liste de tous les dossiers d’un groupe instructeur.", null: false, extras: [:lookahead] do
      argument :order, Types::Order, default_value: :asc, required: false, description: "L’ordre des dossiers.", deprecation_reason: 'Utilisez l’argument `last` à la place.'
      argument :created_since, GraphQL::Types::ISO8601DateTime, required: false, description: "Seulement les dossiers déposés à partir de cette date (incluse), selon `dateDepot`. Ignoré si `updatedSince` est renseigné."
      argument :updated_since, GraphQL::Types::ISO8601DateTime, required: false, description: "Seulement les dossiers modifiés à partir de cette date (incluse), selon `dateDerniereModification`."
      argument :state, Types::DossierType::DossierState, required: false, description: "Seulement les dossiers dans cet état."
      argument :archived, Boolean, required: false, description: "Seulement les dossiers archivés (`true`) ou non archivés (`false`)."
      argument :revision, ID, required: false, description: "Seulement les dossiers sur cette révision de la démarche."
      argument :max_revision, ID, required: false, description: "Seulement les dossiers sur cette révision ou une révision antérieure. Ignoré si `revision` est renseigné."
      argument :min_revision, ID, required: false, description: "Seulement les dossiers sur cette révision ou une révision postérieure. Ignoré si `revision` est renseigné."
    end

    field :deleted_dossiers, Types::DeletedDossierType.connection_type, "Liste de tous les dossiers supprimés d’un groupe instructeur.", null: false do
      argument :order, Types::Order, default_value: :asc, required: false, description: "L’ordre des dossiers supprimés.", deprecation_reason: 'Utilisez l’argument `last` à la place.'
      argument :deleted_since, GraphQL::Types::ISO8601DateTime, required: false, description: "Seulement les dossiers supprimés à partir de cette date (incluse)."
    end

    field :pending_deleted_dossiers, Types::DeletedDossierType.connection_type, "Liste de tous les dossiers en attente de suppression définitive d’un groupe instructeur.", null: false do
      argument :order, Types::Order, default_value: :asc, required: false, description: "L’ordre des dossiers en attente de suppression.", deprecation_reason: 'Utilisez l’argument `last` à la place.'
      argument :deleted_since, GraphQL::Types::ISO8601DateTime, required: false, description: "Seulement les dossiers mis en attente de suppression à partir de cette date (incluse)."
    end

    def dossiers(updated_since: nil, created_since: nil, state: nil, archived: nil, revision: nil, max_revision: nil, min_revision: nil, order:, lookahead:)
      dossiers = object
        .dossiers
        .visible_by_administration
        .for_api_v2

      if state.present?
        dossiers = dossiers.where(state: state)
      end

      if !archived.nil?
        dossiers = dossiers.where(archived: archived)
      end

      if !revision.nil?
        dossiers = dossiers.where(revision: find_revision(revision))
      else
        if !min_revision.nil?
          dossiers = dossiers.joins(:revision).where(procedure_revisions: { created_at: find_revision(min_revision).created_at.. })
        end

        if !max_revision.nil?
          dossiers = dossiers.joins(:revision).where(procedure_revisions: { created_at: ..find_revision(max_revision).created_at })
        end
      end

      if updated_since.present?
        dossiers = dossiers.updated_since(updated_since)
      else
        if created_since.present?
          dossiers = dossiers.created_since(created_since)
        end
      end

      # We wrap dossiers in a custom connection alongsite the lookahead for the query.
      # The custom connection is responsible for preloading paginated dossiers.
      # https://graphql-ruby.org/pagination/custom_connections.html#using-a-custom-connection
      # https://graphql-ruby.org/queries/lookahead.html
      Connections::DossiersConnection.new(dossiers, lookahead: lookahead, deprecated_order: order)
    end

    def deleted_dossiers(deleted_since: nil, order:)
      dossiers = object.deleted_dossiers

      if deleted_since.present?
        dossiers = dossiers.deleted_since(deleted_since)
      end

      Connections::DeletedDossiersConnection.new(dossiers, deprecated_order: order)
    end

    def pending_deleted_dossiers(deleted_since: nil, order:)
      dossiers = object.dossiers.hidden_for_administration

      if deleted_since.present?
        dossiers = dossiers.hidden_since(deleted_since)
      end

      Connections::PendingDeletedDossiersConnection.new(dossiers, deprecated_order: order)
    end

    private

    def find_revision(revision)
      object.procedure.revisions.find(ApplicationRecord.id_from_typed_id(revision))
    end
  end
end
