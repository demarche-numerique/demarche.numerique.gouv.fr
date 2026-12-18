# frozen_string_literal: true

module Maintenance
  class T20261216RemoveUnusedReviewersTask < MaintenanceTasks::Task
    def collection
      Instructeur.unscope(:eager_load)
        .where.not(linked_to(Administrateur, :user_id, :user_id))
        .where.missing(:administrateurs, :exports, :archives, :rdv_connection)
        .where.not(linked_to(AssignTo))
        .where.not(linked_to(InstructeursProcedure))
        .where.not(linked_to(Follow))
        .where.not(linked_to(Commentaire))
        .where.not(linked_to(DossierNotification))
        .where.not(linked_to(Rdv))
        .where.not(linked_to(BulkMessage))
        .where.not(linked_to(BatchOperation))
        .where.not(linked_to(Export))
        .where.not(linked_to(Avis.unscope(:joins).where(claimant_type: Instructeur.name), :claimant_id))
    end

    def count
      collection.count
    end

    def process(instructeur)
      Instructeur.transaction do
        reviewer = Instructeur.unscope(:eager_load).lock.find_by(id: instructeur.id)
        reviewer.destroy! if reviewer && collection.exists?(reviewer.id)
      end
    end

    private

    def linked_to(relation, foreign_key = :instructeur_id, key = :id)
      relation.where(relation.arel_table[foreign_key].eq(Instructeur.arel_table[key])).arel.exists
    end
  end
end
