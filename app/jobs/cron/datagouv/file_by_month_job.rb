# frozen_string_literal: true

class Cron::Datagouv::FileByMonthJob < Cron::Datagouv::BaseJob
  self.schedule_expression = "every month at 3:15"
  HEADERS = ["mois", "nb_dossiers_crees_par_mois", "nb_dossiers_deposes_par_mois", "nb_dossiers_traites_par_mois", "nb_dossiers_traites_supprimes_par_mois"]
  FILE_NAME = "nb_dossiers_par_mois"
  RESOURCE = 'fd0fd64e-bbda-428c-87da-50dffdacee78'

  def perform
    super(RESOURCE, HEADERS, FILE_NAME)
  end

  private

  def data_for(month:)
    [
      month.strftime(DATE_FORMAT),
      created_count(month),
      deposes_count(month),
      traites_count(month),
      traites_supprimes_count(month),
    ]
  end

  def created_count(month)
    start = month.in_time_zone.beginning_of_month
    ids = first_id_created_from(start)...first_id_created_from(start.next_month)

    ids.size - Dossier.where(id: ids, for_procedure_preview: true).count
  end

  def first_id_created_from(time)
    (1..(Dossier.maximum(:id).to_i + 1)).bsearch do |id|
      created_at = Dossier.where(id: id..).order(:id).pick(:created_at)
      created_at.nil? || created_at >= time
    end
  end

  def deposes_count(month)
    Dossier.where(for_procedure_preview: false, depose_at: month.all_month).count +
      DeletedDossier.where(depose_at: month.all_month).count
  end

  def traites_count(month)
    Dossier.where(for_procedure_preview: false, processed_at: month.all_month).count
  end

  def traites_supprimes_count(month)
    DeletedDossier.state_termine.where(created_at: month.all_month).count
  end
end
