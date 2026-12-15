# frozen_string_literal: true

module AccountSelfDeletionConcern
  extend ActiveSupport::Concern

  def self_deletion_offered?
    !administrateur? && !instructeur? && !expert? && !gestionnaire?
  end

  # The dossiers of a procedure requiring FranceConnect+ go only from a session
  # that may open them, as for a transfer or a merge.
  def self_deletion_blocker(user_session)
    if dossiers.state_en_construction_ou_instruction.exists?
      :dossiers_en_cours
    elsif dossiers.unreachable_from_session(user_session).exists?
      :france_connect_plus
    end
  end

  # Locking the dossiers too: a dossier submitted from another tab is either
  # seen by the check, or waits until its brouillon is purged.
  def delete_own_account(user_session)
    deleted = transaction do
      lock!
      dossiers.lock.pluck(:id)
      next false if !self_deletion_offered? || self_deletion_blocker(user_session)

      delete_and_keep_track_dossiers_also_delete_user(nil, reason: :user_removed)
      true
    end

    # An address never verified may be a stranger's, mistyped at sign up.
    UserMailer.account_deleted(email).deliver_later if deleted && email_verified_at?
    deleted
  end
end
