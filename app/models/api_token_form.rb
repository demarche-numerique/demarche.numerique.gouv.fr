# frozen_string_literal: true

class APITokenForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :name, :string
  attribute :duplicated_token_id, :string
  attribute :target, :string
  attribute :procedure_ids, default: -> { [] }
  attribute :follows_clones, :boolean, default: true
  attribute :access, :string
  attribute :network_filtering, :string, default: 'autoAssign'
  attribute :networks, :string
  attribute :lifetime, :string
  attribute :custom_lifetime, :date

  attr_accessor :administrateur, :source_token

  validates :name, presence: true
  validates :allowed_procedure_ids, presence: true, if: :custom_target?
  validates :networks, presence: true, if: :custom_networks?
  validate :networks_are_ip_addresses, if: :custom_networks?
  validate :networks_not_too_wide, if: :custom_networks?
  validates :expires_at, presence: true
  validates :expires_at, comparison: { greater_than_or_equal_to: -> (_) { APIToken.min_expires_at }, less_than_or_equal_to: -> (_) { APIToken.max_expires_at } }, allow_nil: true

  def self.from_token(token, administrateur:)
    own = token.administrateur_id == administrateur.id

    new(
      administrateur:,
      source_token: token,
      duplicated_token_id: token.id,
      name: own ? token.name : I18n.t('administrateurs.api_tokens.copy_name', name: token.name),
      target: own && token.full_access? ? 'all' : 'custom',
      procedure_ids: own ? Array(token.allowed_procedure_ids) : token.procedure_ids_shared_with(administrateur),
      follows_clones: token.full_access? || token.follows_clones?,
      access: token.write_access? ? 'read_write' : 'read',
      network_filtering: token.pending_auto_ip? ? 'autoAssign' : 'customNetworks',
      networks: token.authorized_networks_for_ui.gsub(', ', ' ').presence
    )
  end

  def duplicating? = duplicated_token_id.present?

  def copying? = source_token.present? && source_token.administrateur_id != administrateur.id

  def custom_target? = target == 'custom'

  def custom_networks? = network_filtering == 'customNetworks'

  def allowed_procedure_ids
    if custom_target?
      administrateur.procedure_ids.intersection(procedure_ids.map(&:to_i))
    end
  end

  def authorized_networks
    custom_networks? ? parsed_networks : []
  end

  def expires_at
    if lifetime == 'custom'
      custom_lifetime
    else
      APIToken.selectable_lifetimes[lifetime&.to_sym]&.from_now&.to_date
    end
  end

  def token_attributes
    {
      name:,
      write_access: access == 'read_write',
      allowed_procedure_ids:,
      follows_clones: custom_target? && follows_clones,
      authorized_networks:,
      requires_ip_filtering: true,
    }
  end

  private

  def networks_are_ip_addresses
    errors.add(:networks, :invalid) if parsed_networks.include?(nil)
  end

  def networks_not_too_wide
    errors.add(:networks, :too_wide) if parsed_networks.compact.any? { APIToken.too_wide_network?(it) }
  end

  def parsed_networks = APIToken.parse_networks(networks)
end
