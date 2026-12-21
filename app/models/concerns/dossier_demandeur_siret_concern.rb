# frozen_string_literal: true

module DossierDemandeurSiretConcern
  extend ActiveSupport::Concern

  def demandeur_siret_awaiting_fix? = demandeur_siret&.awaiting_fix? || false

  def siret = etablissement&.siret || demandeur_siret&.siret

  def siren = etablissement ? etablissement.siren : demandeur_siret&.siret&.first(9)

  def fetch_referentiel_champs_awaiting_siret
    champs.filter(&:referentiel?).each do |champ|
      champ.fetch_later! if champ.has_async_external_data? && champ.may_fetch_later?
    end
  end

  def demandeur_siret_component_args(profile)
    {
      siret: demandeur_siret.siret,
      profile:,
      token_rejected: procedure.api_entreprise_token_rejected? || !procedure.api_entreprise_token.usable?,
      error_code: (demandeur_siret.fetch_external_data_exceptions.last&.code if demandeur_siret.external_error?),
    }
  end
end
