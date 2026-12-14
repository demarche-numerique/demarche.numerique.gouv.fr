# frozen_string_literal: true

# The email to an existing account never carries the prefill_token: this browser keeps it,
# tied to the email typed at sign up, so that only this account takes the dossier back.
module ExistingAccountPrefillConcern
  extend ActiveSupport::Concern

  # Long enough to follow the email the next day, in this browser
  EXPIRES_IN = 24.hours

  private

  def remember_existing_account_prefill(user, procedure, prefill_token)
    return if prefill_token.blank?

    prefill = { 'email' => user.email, 'procedure_id' => procedure.id, 'prefill_token' => prefill_token }
    session[:existing_account_prefill] = message_encryptor_service.encrypt_and_sign(prefill, purpose: :existing_account_prefill, expires_in: EXPIRES_IN)
  end

  def take_existing_account_prefill_token(procedure, user)
    return if session[:existing_account_prefill].blank?

    prefill = message_encryptor_service.decrypt_and_verify(session[:existing_account_prefill], purpose: :existing_account_prefill) rescue nil
    if prefill.nil?
      session.delete(:existing_account_prefill)
      return
    end
    return if prefill['email'] != user.email || prefill['procedure_id'] != procedure.id

    session.delete(:existing_account_prefill)
    prefill['prefill_token']
  end
end
