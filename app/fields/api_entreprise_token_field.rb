# frozen_string_literal: true

require "administrate/field/base"

class APIEntrepriseTokenField < Administrate::Field::Base
  def to_s
    token = data
    return I18n.t('manager.api_entreprise_token_field.missing') if token.jwt_token.blank?

    expires_at = token.expires_at
    return I18n.t('manager.api_entreprise_token_field.no_expiration') if expires_at.nil?

    date = I18n.l(expires_at, format: :short_with_time)
    return I18n.t('manager.api_entreprise_token_field.expired', date:) if token.expired?

    I18n.t('manager.api_entreprise_token_field.expires', date:)
  end
end
