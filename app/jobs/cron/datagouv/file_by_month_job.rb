# frozen_string_literal: true

class Cron::Datagouv::FileByMonthJob < Cron::Datagouv::BaseJob
  self.schedule_expression = "every month at 3:15"
  HEADERS = ["mois", "nb_dossiers_crees_par_mois", "nb_dossiers_deposes_par_mois"]
  FILE_NAME = "nb_dossiers_par_mois"
  RESOURCE = 'fd0fd64e-bbda-428c-87da-50dffdacee78'

  def perform
    super(RESOURCE, HEADERS, FILE_NAME)
  end

  private

  def data_for(month:)
    [
      month.strftime(DATE_FORMAT),
      count_for(:created_at, month),
      count_for(:depose_at, month),
    ]
  end

  def count_for(date_column, month)
    Dossier.where(for_procedure_preview: false, date_column => month.all_month).count +
      DeletedDossier.where(date_column => month.all_month).count
  end
end
