# frozen_string_literal: true

module AccountSelfDeletionConcern
  extend ActiveSupport::Concern

  def self_deletion_offered?
    !administrateur? && !instructeur? && !expert? && !gestionnaire?
  end

  # The dossiers of a procedure requiring FranceConnect+ go only from a session
  # that may open them, as for a transfer or a merge.
  def self_deletion_blocker(user_session)
    if dossiers.state_en_instruction.or(dossiers.state_en_construction.visible_by_user).exists?
      :open_dossiers
    elsif dossiers.visible_by_user.joins(:transfer).merge(DossierTransfer.pending).exists?
      :pending_transfer
    elsif dossiers.unreachable_from_session(user_session).exists?
      user_session&.via_france_connect_plus? ? :another_identity : :france_connect_plus
    end
  end

  def self_deletion_dossier_counts
    {
      drafts: dossiers.state_brouillon.count,
      trashed: dossiers.state_en_construction.merge(Dossier.hidden_by_user.or(Dossier.hidden_by_expired)).count,
      decided: dossiers.state_termine.visible_by_administration.count,
    }
  end

  # Locking the dossiers too: a dossier submitted from another tab is either
  # seen by the check, or waits until its brouillon is purged.
  def delete_own_account(user_session)
    with_lock do
      dossiers.lock.pluck(:id)
      next false if !self_deletion_offered? || self_deletion_blocker(user_session)

      delete_and_keep_track_dossiers_also_delete_user(nil, reason: :user_removed)
      true
    end
  end
end
