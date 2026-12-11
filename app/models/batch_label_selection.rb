# frozen_string_literal: true

class BatchLabelSelection
  RESERVATION_LOCK = 'FOR NO KEY UPDATE OF dossiers'

  def self.create_batch!(instructeur:, procedure:, dossier_ids:, checked_label_ids:, untouched_label_ids:, shown_label_ids:)
    BatchOperation.transaction do
      selection = new(instructeur:, procedure:, dossier_ids:, lock: true)
      changes = selection.changes(checked_label_ids:, untouched_label_ids:, shown_label_ids:)

      if selection.dossier_ids.present? && changes.values.any?(&:present?)
        BatchOperation.safe_create!(
          operation: :update_labels,
          instructeur:,
          dossier_ids: selection.dossier_ids,
          **changes
        )
      end
    end
  end

  def initialize(instructeur:, procedure:, dossier_ids:, lock: false)
    @instructeur = instructeur
    @procedure = procedure
    @requested_dossier_ids = dossier_ids
    @lock = lock
  end

  def dossier_ids
    @dossier_ids ||= begin
      scope = BatchOperation
        .new(operation: :update_labels, instructeur: @instructeur)
        .dossiers_safe_scope(@requested_dossier_ids)
        .where(groupe_instructeur_id: @procedure.groupe_instructeurs.select(:id))
        .not_having_batch_operation
        .reorder('dossiers.id')
      scope = scope.lock(RESERVATION_LOCK) if @lock
      scope.pluck('dossiers.id').uniq
    end
  end

  def dossiers_count
    dossier_ids.size
  end

  def state_for(label)
    count = count_for(label.id)

    if count.zero?
      :unchecked
    elsif count == dossiers_count
      :checked
    else
      :mixed
    end
  end

  def changes(checked_label_ids:, untouched_label_ids:, shown_label_ids:)
    checked = checked_label_ids.map(&:to_i)
    untouched = untouched_label_ids.map(&:to_i)
    shown = @procedure.labels.where(id: shown_label_ids).ids

    {
      label_ids_to_add: (shown & checked).filter { count_for(it) < dossiers_count },
      label_ids_to_remove: (shown - checked - untouched).filter { count_for(it) > 0 },
    }
  end

  private

  def count_for(label_id)
    counts_by_label_id.fetch(label_id, 0)
  end

  def counts_by_label_id
    @counts_by_label_id ||= DossierLabel.where(dossier_id: dossier_ids).group(:label_id).distinct.count(:dossier_id)
  end
end
