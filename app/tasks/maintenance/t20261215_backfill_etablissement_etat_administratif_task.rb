# frozen_string_literal: true

module Maintenance
  class T20261215BackfillEtablissementEtatAdministratifTask < MaintenanceTasks::Task
    # Fetches again the etablissement state (etat_administratif, date_fermeture) of the dossiers
    # not yet decided, fetched before it was stored: their badge falls back to the entreprise
    # state. Brouillons are included, as the SIRET is fetched when typed, never on submission.
    # An etablissement belongs either to the demandeur (dossier_id) or to a SIRET champ
    # (champs.etablissement_id): walking the etablissements rather than the dossiers reaches both
    # through their indexes, without reading the champs of every dossier. Only these two columns
    # are written, and the same two keys in the value_json of the SIRET champs, which their columns
    # read; a failed call leaves them empty, and running the task again only fetches what is missing.

    include Dry::Monads[:result]

    # The instance token is shared by most procedures: once refused, every next call fails too.
    # The run stops in error, to start again once the key is renewed.
    class InstanceTokenRefusedError < StandardError; end

    # Reserve quota for normal traffic — the task pauses when < 200 calls remain.
    BACKFILL_REMAINING_THRESHOLD = 200
    BACKFILL_POOL = APIEntreprise::API::DEFAULT_POOL # etablissement endpoint = pool 250

    STATES = Dossier.states.values_at(:brouillon, :en_construction, :en_instruction).freeze

    # The same SIRET comes back in many dossiers (collectivités, large companies): one call for all.
    STATE_CACHE_TTL = 1.day

    throttle_on(backoff: 1.minute) { throttled? }

    def self.throttled?
      remaining = APIEntreprise::RateLimiter.remaining(BACKFILL_POOL)

      (remaining.present? && remaining < BACKFILL_REMAINING_THRESHOLD) ||
        !APIEntreprise::HealthChecker.provider_up?(:insee_sirene)
    end

    def collection
      Etablissement
        .where(etat_administratif: nil)
        .where.not(siret: nil)
        .where(<<~SQL.squish, states: STATES)
          EXISTS (SELECT 1 FROM dossiers WHERE dossiers.id = etablissements.dossier_id AND dossiers.state IN (:states))
          OR EXISTS (
            SELECT 1 FROM champs JOIN dossiers ON dossiers.id = champs.dossier_id
            WHERE champs.etablissement_id = etablissements.id AND dossiers.state IN (:states)
          )
        SQL
        .includes(dossier: :procedure, champ_data: { dossier: :procedure })
    end

    def count
      # Counting runs both EXISTS over the whole table, champs included: it would hit the statement timeout.
    end

    def process(etablissement)
      Sentry.set_tags(etablissement: etablissement.id)

      procedure = (etablissement.dossier || etablissement.champ_data&.dossier)&.procedure
      return if procedure.nil?

      if !procedure.api_entreprise_token_usable?
        # A missing or expired instance key would skip every procedure using it, and the run would still succeed.
        raise InstanceTokenRefusedError, "The instance API Entreprise token is missing or expired" if !procedure.specific_api_entreprise_token?

        return
      end

      Sentry.set_tags(procedure: procedure.id)

      state = fetch_state(etablissement.siret, procedure)
      store_state(etablissement, state) if state.present?
    rescue InstanceTokenRefusedError => e
      Sentry.capture_exception(e)
      raise
    rescue => e
      # One broken etablissement must not stop the run: a new run would start over from the first id.
      Sentry.capture_exception(e)
    end

    private

    def fetch_state(siret, procedure)
      Rails.cache.fetch("#{self.class.name}:#{siret}", expires_in: STATE_CACHE_TTL, skip_nil: true) do
        case APIEntreprise::Sirene.fetch_etablissement(siret, procedure.id)
        in Success(fetched) if fetched.etat_administratif.present?
          { etat_administratif: fetched.etat_administratif, date_fermeture: fetched.date_fermeture }
        in Failure(code:) if code.in?(ExternalDataException::CREDENTIALS_CODES)
          raise InstanceTokenRefusedError, "API Entreprise refused the instance token" if !procedure.specific_api_entreprise_token?

          procedure.mark_api_entreprise_token_as_rejected!
          nil
        else
          nil
        end
      end
    end

    # In one transaction: an etablissement left without its champs would never be picked up again.
    # The keys are merged in SQL, so a SIRET typed again meanwhile is not overwritten.
    def store_state(etablissement, state)
      champ_state = { "etat_administratif" => state[:etat_administratif], "date_fermeture" => state[:date_fermeture]&.iso8601 }.compact

      Etablissement.transaction do
        etablissement.update_columns(state)
        ChampData.where(etablissement_id: etablissement.id)
          .update_all(["value_json = COALESCE(value_json, '{}'::jsonb) || ?::jsonb", champ_state.to_json])
      end
    end
  end
end
