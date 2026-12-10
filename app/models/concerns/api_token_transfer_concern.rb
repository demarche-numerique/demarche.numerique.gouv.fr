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

  def missing_procedures_by_co_administrator
    named_procedures = procedures.order(:libelle).pluck(:id, :libelle)
    administered_ids = AdministrateursProcedure.without_manager
      .where(procedure_id: named_procedures.map(&:first))
      .where.not(administrateur_id:)
      .pluck(:administrateur_id, :procedure_id)
      .group_by(&:first)
      .transform_values { it.map(&:last).to_set }

    Administrateur.where(id: administered_ids.keys)
      .map { |administrateur| [administrateur, named_procedures.reject { |id, _| id.in?(administered_ids[administrateur.id]) }] }
      .sort_by { |administrateur, missing| [missing.size, administrateur.email] }
      .to_h
  end

  def propose_transfer!(recipient, by:)
    with_lock do
      proposed = administrateur_id == by.id && transferable? && transferable_to?(recipient)
      update!(transfer_recipient: recipient) if proposed
      proposed
    end
  end

  def cancel_transfer!(by:)
    with_lock do
      pending = transfer_recipient_id.present? && by.id.in?([administrateur_id, transfer_recipient_id])
      update!(transfer_recipient: nil) if pending
      pending
    end
  end

  def accept_transfer!(by:)
    with_lock do
      outcome = transfer_outcome_for(by)
      hand_over_to!(by) if outcome == :accepted
      outcome
    end
  end

  def hand_over_to!(recipient)
    pin_procedures(procedure_ids_handed_over_to(recipient))
    update!(administrateur: recipient, transfer_recipient: nil)
  end

  private

  def procedure_ids_handed_over_to(recipient)
    ids = procedure_ids_administered_by(administrateur)
    ids = ids.intersection(allowed_procedure_ids) if !full_access?
    ids.intersection(procedure_ids_administered_by(recipient))
  end

  def procedure_ids_administered_by(administrateur)
    administrateur.procedures.with_discarded.merge(AdministrateursProcedure.without_manager).ids
  end

  def transfer_outcome_for(recipient)
    if transfer_recipient_id != recipient.id || !transferable?
      :withdrawn
    elsif !transferable_to?(recipient)
      :ineligible
    else
      :accepted
    end
  end
end
