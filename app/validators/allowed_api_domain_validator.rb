# frozen_string_literal: true

# A url the platform sends requests to: its host is a .gouv.fr name
# (beta.gouv.fr ones excepted) or one the team listed in
# ALLOWED_API_DOMAINS_FROM_FRONTEND, subdomains included. Names are not
# resolved: the web servers cannot query the DNS.
class AllowedAPIDomainValidator < ActiveModel::EachValidator
  class << self
    def allowed?(url)
      host = Addressable::URI.parse(url)&.host&.downcase&.delete_suffix('.')
      return false if host.blank?

      (host.end_with?('.gouv.fr') && !within?(host, 'beta.gouv.fr')) || allowed_hosts.any? { within?(host, it) }
    rescue Addressable::URI::InvalidURIError
      false
    end

    private

    def allowed_hosts
      ENV.fetch('ALLOWED_API_DOMAINS_FROM_FRONTEND', '').split(',').filter_map { Addressable::URI.parse(it.strip).host&.downcase rescue nil }
    end

    def within?(host, domain) = host == domain || host.end_with?(".#{domain}")
  end

  def validate_each(record, attribute, value)
    # one reason to refuse a url is enough
    return if record.errors.include?(attribute)

    record.errors.add(attribute, :not_allowed, contact_email: CONTACT_EMAIL) unless self.class.allowed?(value)
  end
end
