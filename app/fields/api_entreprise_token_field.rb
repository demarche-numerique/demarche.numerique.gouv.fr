# frozen_string_literal: true

require "administrate/field/base"

class APIEntrepriseTokenField < Administrate::Field::Base
  def to_s
    token = data
    if token.jwt_token.present?
      expires_at = token.expires_at
      return "Token présent, sans expiration" if expires_at.nil?
      return "Token présent, expiré le #{I18n.l(expires_at, format: :short_with_time)}" if token.expired?
      return "Token présent, expirera le #{I18n.l(expires_at, format: :short_with_time)}"

    else
      "Pas de token"
    end
  end
end
