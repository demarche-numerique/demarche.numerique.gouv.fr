# frozen_string_literal: true

class APIToken < ApplicationRecord
  include ActiveRecord::SecureToken
  include APITokenProceduresConcern

  # A leaked token stays usable until it expires: cap how long that window can be.
  MAX_LIFETIME = ENV.fetch('API_TOKEN_MAX_LIFETIME_IN_DAYS') { 365 }.to_i.days

  # Expressed in days so that they compare exactly with MAX_LIFETIME, and so
  # that a preset never lands past the cap on a leap year.
  LIFETIMES = { oneWeek: 7.days, oneMonth: 30.days, sixMonths: 182.days, oneYear: 365.days }.freeze

  belongs_to :administrateur, inverse_of: :api_tokens

  # Tokens created before we made it mandatory have no expiration date. They are
  # still valid, so the validations only run on create.
  validates :expires_at, presence: true, on: :create
  # allow_nil keeps the blank case to the presence validation above, instead of
  # reporting it twice.
  validates :expires_at,
            comparison: {
              greater_than_or_equal_to: -> (_) { min_expires_at },
              less_than_or_equal_to: -> (_) { max_expires_at },
            },
            allow_nil: true,
            on: :create

  # Only the networks being added are checked: a token already on a wider range
  # keeps working, and can still be narrowed or lose an address.
  validate :authorized_networks_not_too_wide, if: :authorized_networks_changed?

  # Version 1 and 2 tokens stopped authenticating when v1 was sunset; nothing
  # promotes them back. Naming the rule here keeps it from living only inside
  # authenticate, where the expiration notices could not reach it.
  #
  # Open-ended so a future version is authenticable by default: a whitelist
  # pinned to 3 would silently reject the next format everywhere at once.
  # Administrateur#merge already reasons this way when it moves tokens over.
  scope :authenticable, -> { where(version: 3..) }

  scope :expiring_within, -> (duration) { where(expires_at: Date.today..duration.from_now) }

  scope :without_any_expiration_notice_sent_within, -> (duration) do
    where.not('(expires_at - (?::interval)) <= some(expiration_notices_sent_at)', duration.iso8601)
  end

  scope :with_a_bigger_lifetime_than, -> (duration) do
    where('? < expires_at - created_at', duration.iso8601)
  end

  scope :with_expiration_notice_to_send_for, -> (duration) do
    # example for duration = 1.month
    # take all tokens that can still authenticate
    # that expire in the next month
    # with a lifetime bigger than 1 month
    # without any expiration notice sent for that period
    authenticable
      .expiring_within(duration)
      .with_a_bigger_lifetime_than(duration)
      .without_any_expiration_notice_sent_within(duration)
  end

  def context
    {
      administrateur_id:,
      api_token_id: id,
      procedure_ids:,
      write_access:,
    }
  end

  def procedure_ids
    if full_access?
      administrateur.procedures.ids
    else
      administrateur.procedures.ids.intersection(allowed_procedure_ids)
    end
  end

  def procedures
    Procedure.where(id: procedure_ids)
  end

  def full_access?
    allowed_procedure_ids.nil?
  end

  # Prefix is made of the first 6 characters of the uuid base64 encoded
  # it does not leak plain token
  def prefix
    Base64.urlsafe_encode64(id).slice(0, 5)
  end

  def store_new_ip(ip)
    set = Set.new(stored_ips)
    if set.add?(IPAddr.new(ip))
      update!(stored_ips: set.to_a)
    end
  end

  # IPAddr#== ignores the prefix: without this, changing only the prefix of a
  # network is neither detected nor saved.
  def authorized_networks=(networks)
    authorized_networks_will_change!
    super
  end

  def authorized_cidrs = authorized_networks.map { "#{it}/#{it.prefix}" }

  def authorized_networks_for_ui = authorized_cidrs.join(', ')

  def forbidden_network?(ip)
    return false if authorized_networks.blank?

    authorized_networks.none? { |range| range.include?(ip) }
  end

  def assign_first_ip!(ip)
    return if !requires_ip_filtering? || authorized_networks.any?

    update!(authorized_networks: [IPAddr.new(ip)])
  end

  def pending_auto_ip?
    requires_ip_filtering? && authorized_networks.empty?
  end

  def expired?
    expires_at&.past?
  end

  def expiring_soon?
    !!expires_at&.between?(Date.current, 1.month.from_now.to_date)
  end

  class << self
    def selectable_lifetimes
      LIFETIMES.filter { |_, lifetime| lifetime <= MAX_LIFETIME }
    end

    def min_expires_at = Date.tomorrow

    def max_expires_at
      MAX_LIFETIME.from_now.to_date
    end

    def generate(administrateur, expires_at: max_expires_at, **attributes)
      plain_token = generate_unique_secure_token
      encrypted_token = BCrypt::Password.create(plain_token)
      api_token = create!(name: Date.today.strftime('Jeton d’API généré le %d/%m/%Y'), **attributes, administrateur:, encrypted_token:, token_digest: digest(plain_token), expires_at:)
      bearer = BearerToken.new(api_token.id, plain_token)
      [api_token, bearer.to_string]
    end

    def digest(plain_token) = Digest::SHA256.hexdigest(plain_token)

    def remove_procedure(procedure_id, administrateur:)
      where(administrateur:)
        .where('?::bigint = ANY(allowed_procedure_ids)', procedure_id)
        .update_all(['allowed_procedure_ids = array_remove(allowed_procedure_ids, ?::bigint)', procedure_id])
    end

    def authenticate(bearer_string)
      bearer = BearerToken.from_string(bearer_string)

      return if bearer.nil?

      api_token = authenticable.find_by(id: bearer.api_token_id)

      return if api_token.nil?

      api_token.matches?(bearer.plain_token) ? api_token : nil
    end

    def too_wide_network?(network)
      minimum_prefix =
        if network.ipv4?
          24
        elsif network.ipv4_mapped?
          96 + 24
        else
          48
        end

      network.prefix < minimum_prefix
    end

    def parse_networks(networks)
      networks.to_s.split.map do
        # IPAddr accepts a zone (fe80::1%eth0), which the inet type rejects, and
        # reads everything after the first slash as the mask: 10.0.0.1/255.255.255.0/1
        # would be stored as 0.0.0.0/1.
        IPAddr.new(it) if it.count('/') <= 1 && !it.include?('%')
      rescue IPAddr::Error
        nil
      end
    end
  end

  def last_used_at
    last_v2_authenticated_at || last_v1_authenticated_at
  end

  def matches?(plain_token)
    if token_digest.present?
      ActiveSupport::SecurityUtils.secure_compare(token_digest, self.class.digest(plain_token))
    elsif BCrypt::Password.new(encrypted_token) == plain_token
      update_column(:token_digest, self.class.digest(plain_token))
      true
    else
      false
    end
  end

  private

  def authorized_networks_not_too_wide
    # Compared as CIDR, since IPAddr#== ignores the prefix.
    saved_cidrs = authorized_networks_in_database.map { "#{it}/#{it.prefix}" }
    added_networks = authorized_networks.reject { saved_cidrs.include?("#{it}/#{it.prefix}") }

    if added_networks.any? { self.class.too_wide_network?(it) }
      errors.add(:authorized_networks, :too_wide)
    end
  end

  class BearerToken < Data.define(:api_token_id, :plain_token)
    def to_string
      Base64.urlsafe_encode64([api_token_id, plain_token].join(';'))
    end

    def self.from_string(bearer_token)
      return if bearer_token.nil?

      api_token_id, plain_token = Base64.urlsafe_decode64(bearer_token).split(';')
      BearerToken.new(api_token_id, plain_token) if plain_token
    rescue ArgumentError
    end
  end
end
