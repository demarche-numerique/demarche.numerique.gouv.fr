# frozen_string_literal: true

class RecoveryService
  def self.recoverable_procedures(previous_user:, siret:)
    return [] if previous_user.nil?

    previous_user.dossiers
      .includes(:procedure)
      .joins(:etablissement)
      .where(etablissements: { siret: })
      .pluck('procedures.id, procedures.libelle')
      .tally
      .map { |(procedure_id, libelle), count| { procedure_id:, libelle:, count: } }
      .sort_by { |h| [-h[:count], h[:libelle]] }
  end

  def self.recover_procedure!(previous_user:, next_user:, siret:, procedure_ids:)
    recoverable_procedure_ids = recoverable_procedures(previous_user: previous_user, siret: siret)
      .map { _1[:procedure_id] }

    dossiers = procedure_ids
      .filter { |id| id.in?(recoverable_procedure_ids) }
      .then do |p_ids|
        previous_user.dossiers
          .joins(:procedure, :etablissement)
          .where(procedure: { id: p_ids })
          .where(etablissements: { siret: })
      end

    dossier_ids = dossiers.pluck(:id)
    dossier_ids.map do |id|
      {
        dossier_id: id,
        from: previous_user.email,
        from_support: false,
        to: next_user.email,
      }
    end.then { |array| DossierTransferLog.create(array) }

    Dossier.transaction do
      dossiers.update_all(user_id: next_user.id)
      # After the owner change: a build of suggestions on these dossiers running meanwhile is purged
      # or sees the new owner; suggestions it copies from them as sources are hidden by `displayable`.
      ChampSuggestion.purge_for(dossier_ids)
    end
  end
end
