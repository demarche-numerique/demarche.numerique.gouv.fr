# frozen_string_literal: true

class Rack::Attack
  # Note: limits use Rails.cache, which is global between our webservers.

  class << self
    def rack_attack_enabled?
      ENV['RACK_ATTACK_ENABLE'] == 'true'
    end
  end

  throttle('/users/sign_in/ip', limit: 25, period: 15.seconds) do |req|
    if req.path == '/users/sign_in' && req.post? && rack_attack_enabled?
      req.remote_ip
    end
  end

  throttle('/pro_connect/migration/code/ip', limit: 10, period: 1.minute) do |req|
    if req.path == '/pro_connect/migration/code' && req.post? && rack_attack_enabled?
      req.remote_ip
    end
  end

  throttle('stats/ip', limit: 5, period: 15.seconds) do |req|
    if req.path == '/stats' && rack_attack_enabled?
      req.remote_ip
    end
  end

  throttle('contact/ip', limit: 5, period: 30.seconds) do |req|
    if req.path == '/contact' && req.post? && rack_attack_enabled?
      req.remote_ip
    end
  end

  throttle('profil/mot-de-passe/ip', limit: 5, period: 60.seconds) do |req|
    if req.path == '/profil/mot-de-passe' && req.patch? && rack_attack_enabled?
      req.remote_ip
    end
  end

  # API prefill : la création est imbriquée sous la démarche, d'où le motif plutôt
  # qu'une égalité. Le nom du throttle reste la clé de cache historique.
  throttle('/api/public/v1/dossiers/ip', limit: 15, period: 15.seconds) do |req|
    if req.post? && req.path.match?(%r{\A/api/public/v1/demarches/\d+/dossiers\z}) && rack_attack_enabled?
      req.remote_ip
    end
  end

  # Public stats of a procedure: the queries behind them are heavy, and the
  # endpoint is served without authentication. Same order of magnitude as /stats.
  throttle('/api/public/v1/stats/ip', limit: 5, period: 15.seconds) do |req|
    if req.get? && req.path.match?(%r{\A/api/public/v1/demarches/\d+/stats(\.\w+)?\z}) && rack_attack_enabled?
      req.remote_ip
    end
  end

  throttle('referentiel_search_per_ip', limit: 60, period: 1.minute) do |req|
    req.remote_ip if req.post? && req.path.match?(/data_sources\/referentiel/) && rack_attack_enabled?
  end

  throttle('/api/v2/graphql', limit: ENV.fetch('RACK_ATTACK_GRAPHQL_LIMIT', 400).to_i, period: 1.minute) do |req|
    if req.post? && req.path.start_with?("/api/v2/graphql") && rack_attack_enabled?
      req.get_header('HTTP_AUTHORIZATION')
    end
  end

  Rack::Attack.safelist('allow trusted ips') do |req|
    IPService.ip_trusted?(req.remote_ip)
  end
end

Rack::Attack.throttled_response_retry_after_header = true
Rack::Attack.throttled_responder = lambda do |request|
  match_data = request.env['rack.attack.match_data']
  now = match_data[:epoch_time]
  reset = (now + (match_data[:period] - now % match_data[:period]))

  headers = {
    # 'RateLimit-Limit' => match_data[:limit].to_s,
    'RateLimit-Remaining' => '0',
    'RateLimit-Reset' => reset.to_s,
  }

  [
    429, headers, [
      "Vous avez effectué trop de requêtes en peu de temps. Merci de patienter quelques instants avant de réessayer.\n" +
      "You have made too many requests in a short time. Please wait a moment before trying again.\n",
    ],
  ]
end
