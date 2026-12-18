# frozen_string_literal: true

class ReaffecterDossiersJob < ApplicationJob
  queue_as :critical

  discard_on ActiveJob::DeserializationError

  BATCH_SIZE = 500

  def perform(groupe_instructeur, target_group, administrateur)
    groupes = [groupe_instructeur, target_group]

    groupe_instructeur.dossiers.ids.each_slice(BATCH_SIZE) do |dossier_ids|
      groupes.each(&:keep_reaffectation_in_progress!)
      dossier_ids.each { reaffecter(it, groupe_instructeur, target_group, administrateur) }
    end
  ensure
    groupes&.each(&:end_reaffectation!)
  end

  private

  def reaffecter(dossier_id, groupe_instructeur, target_group, administrateur)
    Dossier.transaction do
      dossier = Dossier.lock.find_by(id: dossier_id, groupe_instructeur:)
      dossier&.assign_to_groupe_instructeur(target_group, DossierAssignment.modes.fetch(:manual), administrateur)
    end
  end
end
