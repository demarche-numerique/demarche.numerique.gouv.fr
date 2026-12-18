# frozen_string_literal: true

class ReaffecterDossiersJob < ApplicationJob
  queue_as :critical

  def perform(groupe_instructeur, target_group, administrateur)
    groupe_instructeur.dossiers.find_each do |dossier|
      dossier.with_lock do
        next if dossier.groupe_instructeur_id != groupe_instructeur.id

        dossier.assign_to_groupe_instructeur(target_group, DossierAssignment.modes.fetch(:manual), administrateur)
      end
    end

    groupe_instructeur.end_reaffectation!
  end
end
