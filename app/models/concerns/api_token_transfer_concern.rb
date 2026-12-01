# frozen_string_literal: true

module APITokenTransferConcern
  extend ActiveSupport::Concern

  included do
    belongs_to :transfer_recipient, class_name: 'Administrateur', optional: true
  end

  def transferable?
    authenticable? && !expired? && procedure_ids.any? && missing_procedure_ids_for(administrateur).empty?
  end

  def missing_procedure_ids_for(administrateur)
    procedure_ids - administrateur.procedure_ids_without_manager
  end

  def transferable_to?(administrateur)
    administrateur.id != administrateur_id && missing_procedure_ids_for(administrateur).empty?
  end

  def missing_procedure_count_by_co_administrator
    ids = procedure_ids
    counts = AdministrateursProcedure.without_manager
      .where(procedure_id: ids)
      .where.not(administrateur_id:)
      .group(:administrateur_id)
      .count

    Administrateur.where(id: counts.keys)
      .map { [it, ids.size - counts[it.id]] }
      .sort_by { |administrateur, missing| [missing, administrateur.email] }
      .to_h
  end

  def propose_transfer!(recipient, by:)
    with_lock do
      proposed = administrateur_id == by.id && transferable? && transferable_to?(recipient)
      update!(transfer_recipient: recipient) if proposed
      proposed
    end
  end
end
