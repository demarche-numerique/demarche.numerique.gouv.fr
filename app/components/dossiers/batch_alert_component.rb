# frozen_string_literal: true

class Dossiers::BatchAlertComponent < ApplicationComponent
  attr_reader :batch

  def initialize(batch:, procedure:)
    @batch = batch
    @procedure = procedure

    @batch.seen! if @batch.finished_unseen?
  end

  def wrapper_data
    if !@batch.finished_at?
      { controller: "turbo-poll", turbo_poll_url_value: polling_batch_operation_instructeur_procedure_path(@procedure, batch: @batch), turbo_poll_interval_value: 2_000 }
    elsif @batch.errors?
      { controller: "element-remove" }
    else
      { controller: "auto-remove", auto_remove_delay_value: 5000 }
    end
  end

  def procedure_path
    instructeur_procedure_path(@procedure, statut: params[:statut])
  end
end
