# frozen_string_literal: true

class Profile::AccountDeletionCardComponent < ApplicationComponent
  MODAL_ID = 'account-deletion-modal'
  FORM_ID = 'account-deletion-form'

  private

  def render? = current_user.self_deletion_offered?

  def blocker = current_user.self_deletion_blocker(Current.user_session)
end
