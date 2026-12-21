# frozen_string_literal: true

class BatchLabelSelection
  RESERVATION_LOCK = 'FOR NO KEY UPDATE OF dossiers'

  def self.create_batch!(instructeur:, procedure:, dossier_ids:, label_states:)
    BatchOperation.transaction do
      selection = new(instructeur:, procedure:, dossier_ids:, lock: true)
      changes = selection.changes(label_states)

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

  # label_states holds only the labels the instructeur toggled, as { id => '1' | '0' }:
  # a label left out never changes, even if a colleague changed it since the menu was opened
  def changes(label_states)
    checked = label_states.to_h { |id, state| [id.to_i, state.to_s == '1'] }
    ids = @procedure.labels.where(id: checked.keys).ids

    {
      label_ids_to_add: ids.filter { checked[it] && count_for(it) < dossiers_count },
      label_ids_to_remove: ids.filter { !checked[it] && count_for(it) > 0 },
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
