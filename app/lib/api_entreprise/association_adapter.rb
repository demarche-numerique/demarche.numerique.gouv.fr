# frozen_string_literal: true

# SIAF pour les démarches flaggées dont le jeton a le scope associations_mi_siaf ;
# djepva sinon : fondations (93xx) hors SIAF, et pannes SIAF.
class APIEntreprise::AssociationAdapter
  include Dry::Monads[:result]

  SIAF_PROVIDERS = [:siaf_associations, :siaf_associations_dossiers].freeze
  DJEPVA_PROVIDER = :djepva_association

  def self.for(procedure:, identifier:, forme_juridique_code: nil)
    djepva = APIEntreprise::RNAAdapter.new(identifier, procedure.id)
    return djepva if !siaf?(procedure:, forme_juridique_code:) || siaf_down?

    new(APIEntreprise::SiafAdapter.new(identifier, procedure.id), fallback: djepva)
  end

  def self.siaf?(procedure:, forme_juridique_code: nil)
    procedure.feature_enabled?(:siaf_associations) &&
      procedure.api_entreprise_token.can_fetch_siaf_associations? &&
      !fondation?(forme_juridique_code)
  end

  def self.siaf_down? = SIAF_PROVIDERS.any? { !APIEntreprise::HealthChecker.provider_up?(it) }

  def self.djepva_down? = !APIEntreprise::HealthChecker.provider_up?(DJEPVA_PROVIDER)

  def self.fondation?(forme_juridique_code)
    forme_juridique_code.to_s.start_with?('93')
  end
  private_class_method :fondation?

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
