# frozen_string_literal: true

class Dossiers::BatchAlertComponent < ApplicationComponent
  attr_reader :batch

  def initialize(batch:, procedure:)
    @batch = batch
    @procedure = procedure

    @finished_unseen = @batch.finished_unseen?
    @batch.seen! if @finished_unseen
  end

  def should_refresh?
    !@batch.finished_at? || @finished_unseen
  end

  def text_success(stage)
    count = batch.total_count
    success_count = batch.success_count

    return t(".#{text_key}.#{stage}.text_none") if stage == :finish && batch.update_labels? && count == 1 && success_count == 0

    t(".#{text_key}.#{stage}.text_success", count:, success_count:)
  end

  def procedure_path
    instructeur_procedure_path(@procedure, statut: params[:statut])
  end

  private

  def text_key
    batch.update_labels? ? "#{batch.operation}.#{labels_variant}" : batch.operation
  end

  def labels_variant
    if batch.label_ids_to_add.present?
      batch.label_ids_to_add.one? ? "added_one" : "added_many"
    else
      Array(batch.label_ids_to_remove).one? ? "removed_one" : "removed_many"
    end
  end
end
