# frozen_string_literal: true

module ProcedureContextConcern
  extend ActiveSupport::Concern

  include Devise::Controllers::StoreLocation
  include Devise::StoreLocationExtension

  def restore_procedure_context
    return unless has_stored_procedure_path?

    @procedure = find_procedure_in_context

    if @procedure.blank?
      invalid_procedure_context
    else
      @prefill_token = find_prefill_token_in_context
    end
  end

  private

  def has_stored_procedure_path?
    get_stored_location_for(:user)&.start_with?('/commencer/')
  end

  def find_procedure_in_context
    uri = URI(get_stored_location_for(:user))
    path_components = uri.path.split('/')

    Procedure.publiees_ou_brouillons.find_with_path(path_components[2]).first
  end

  def find_prefill_token_in_context
    uri = URI(get_stored_location_for(:user))
    Rack::Utils.parse_nested_query(uri.query)["prefill_token"]
  end

  # The links of our emails to existing accounts carry no prefill_token: while the
  # prefilled dossier has no owner, take it from the location stored for this procedure.
  def unclaimed_prefill_token_for(procedure)
    return if stored_location_email_for(:user).blank? || !has_stored_procedure_path?

    prefill_token = find_prefill_token_in_context
    prefill_token if prefill_token.present? && procedure.dossiers.prefilled_orphan.state_brouillon.exists?(prefill_token:)
  end

  def invalid_procedure_context
    clear_stored_location_for(:user)
    flash.alert = t('errors.messages.procedure_not_found')
    redirect_to root_path
  end
end
