# frozen_string_literal: true

class Profile::AccountDeletionCardComponent < ApplicationComponent
  MODAL_ID = 'account-deletion-modal'
  FORM_ID = 'account-deletion-form'

  private

  def render? = current_user.self_deletion_offered?

  def blocker = current_user.self_deletion_blocker(Current.user_session)

  def dossier_counts = @dossier_counts ||= current_user.self_deletion_dossier_counts

  def guests_count = @guests_count ||= Invite.where(dossier: current_user.dossiers).distinct.count(:email)
end
