# frozen_string_literal: true

class Dossiers::BatchAlertComponent < ApplicationComponent
  attr_reader :batch

  def initialize(batch:, procedure:)
    @batch = batch
    @procedure = procedure

    @batch.seen! if @batch.finished_unseen?
  end

  def should_refresh?
    !@batch.finished_at?
  end

  def procedure_path
    instructeur_procedure_path(@procedure, statut: params[:statut])
  end
end
