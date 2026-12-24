# frozen_string_literal: true

# SIAF pour les démarches flaggées dont le jeton a le scope associations_mi_siaf ;
# djepva sinon : formes juridiques hors SIAF, et pannes SIAF.
class APIEntreprise::AssociationAdapter
  include Dry::Monads[:result]

  SIAF_PROVIDERS = [:siaf_associations, :siaf_associations_dossiers].freeze
  DJEPVA_PROVIDER = :djepva_association
  # Catégories juridiques INSEE absentes de SIAF, couvertes par djepva.
  HORS_SIAF_FORMES_JURIDIQUES = [
    '9260', # association de droit local (Bas-Rhin, Haut-Rhin, Moselle)
    '9300', # fondation
  ].freeze

  def self.for(procedure:, identifier:, forme_juridique_code: nil)
    djepva = APIEntreprise::RNAAdapter.new(identifier, procedure.id)
    return djepva if !siaf?(procedure:, forme_juridique_code:) || siaf_down?

    new(APIEntreprise::SiafAdapter.new(identifier, procedure.id), fallback: djepva)
  end

  def self.siaf?(procedure:, forme_juridique_code: nil)
    procedure.feature_enabled?(:siaf_associations) &&
      procedure.api_entreprise_token.can_fetch_siaf_associations? &&
      !hors_siaf?(forme_juridique_code)
  end

  def self.siaf_down? = SIAF_PROVIDERS.any? { !APIEntreprise::HealthChecker.provider_up?(it) }

  def self.djepva_down? = !APIEntreprise::HealthChecker.provider_up?(DJEPVA_PROVIDER)

  def self.hors_siaf?(forme_juridique_code)
    HORS_SIAF_FORMES_JURIDIQUES.include?(forme_juridique_code.to_s)
  end
  private_class_method :hors_siaf?

  def initialize(siaf, fallback:)
    @siaf = siaf
    @fallback = fallback
  end

  def to_params
    case @siaf.to_params
    in Failure(retryable: true, type:, code:, **) if !self.class.djepva_down?
      Rails.logger.info("APIEntreprise SIAF associations failed, falling back to djepva: type=#{type} code=#{code}")
      @fallback.to_params
    in result
      result
    end
  end
end
