# frozen_string_literal: true

module Maintenance
  class T20261215BackfillEtablissementEtatAdministratifTask < MaintenanceTasks::Task
    # Fetches again the etablissement state (etat_administratif, date_fermeture) of the dossiers
    # still in progress, fetched before it was stored: their badge falls back to the entreprise
    # state. Two etablissements per dossier at most need it: the demandeur one and those of the
    # SIRET champs. Only these two columns are written, and the same two keys in the value_json of
    # the SIRET champs, which their columns read; a failed call leaves them empty, and running the
    # task again only fetches what is still missing.

    include Dry::Monads[:result]

    # Reserve quota for normal traffic — the task pauses when < 200 calls remain.
    BACKFILL_REMAINING_THRESHOLD = 200
    BACKFILL_POOL = APIEntreprise::API::DEFAULT_POOL # etablissement endpoint = pool 250

    throttle_on(backoff: 1.minute) { throttled? }

    def self.throttled?
      remaining = APIEntreprise::RateLimiter.remaining(BACKFILL_POOL)

      (remaining.present? && remaining < BACKFILL_REMAINING_THRESHOLD) ||
        !APIEntreprise::HealthChecker.provider_up?(:insee_sirene)
    end

    def collection
      Dossier.where(state: [Dossier.states.fetch(:en_construction), Dossier.states.fetch(:en_instruction)])
    end

    def process(dossier)
      siret_champs = dossier.champ_data.where.not(etablissement_id: nil).to_a
      etablissements = etablissements_without_state(dossier, siret_champs)
      return if etablissements.empty?

      procedure = dossier.procedure
      return if !procedure.api_entreprise_token_usable?

      Sentry.set_tags(dossier: dossier.id, procedure: procedure.id)

      etablissements.group_by(&:siret).each do |siret, same_siret|
        case APIEntreprise::Sirene.fetch_etablissement(siret, procedure.id)
        in Success(fetched) if fetched.etat_administratif.present?
          store_state(fetched, same_siret, siret_champs)
        in Failure(code:) if code.in?(ExternalDataException::CREDENTIALS_CODES)
          # The other etablissements would hit the same wall.
          procedure.mark_api_entreprise_token_as_rejected! if procedure.specific_api_entreprise_token?
          break
        else
          nil
        end
      end
    end

    private

    def etablissements_without_state(dossier, siret_champs)
      Etablissement
        .where(dossier_id: dossier.id)
        .or(Etablissement.where(id: siret_champs.map(&:etablissement_id)))
        .where(etat_administratif: nil)
        .where.not(siret: nil)
        .to_a
    end

    def store_state(fetched, etablissements, siret_champs)
      state = { etat_administratif: fetched.etat_administratif, date_fermeture: fetched.date_fermeture }
      etablissements.each { it.update_columns(state) }

      champ_state = { "etat_administratif" => state[:etat_administratif], "date_fermeture" => state[:date_fermeture]&.iso8601 }.compact
      siret_champs
        .filter { it.etablissement_id.in?(etablissements.map(&:id)) }
        .each { it.update_columns(value_json: (it.value_json || {}).merge(champ_state)) }
    end
  end
end
