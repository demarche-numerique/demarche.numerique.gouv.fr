# frozen_string_literal: true

Sentry.init do |config|
  if ENV['http_proxy'].present?
    config.transport.proxy = ENV['http_proxy']
  end

  config.dsn = ENV.enabled?("SENTRY") ? ENV["SENTRY_DSN_RAILS"] : nil
  config.send_default_pii = false
  config.release = ApplicationVersion.current
  config.environment = ENV['SENTRY_CURRENT_ENV'] || Rails.env
  config.enabled_environments = ['production', ENV['SENTRY_CURRENT_ENV'].presence].compact
  config.breadcrumbs_logger = [:active_support_logger]
  config.app_dirs_pattern = %r{#{Regexp.escape(Rails.root.to_s)}/(app|bin|config|db|lib)/}

  # Lambdas so the app constants are resolved at call time, not at boot.
  config.traces_sampler = -> (sampling_context) { SentryTraces.sample_rate(sampling_context) }
  config.before_send = -> (event, hint) { SentryJobArguments.scrub(SentryFingerprint.call(event, hint)) }
  # A sampled job transaction carries the contexts of its scope, the Sidekiq
  # payload included, and never goes through before_send.
  config.before_send_transaction = -> (event, _hint) { SentryJobArguments.scrub(SentryTraces.drop_short_spans(event)) }

  # Note: sentry-ruby's :graphql patch is intentionally NOT enabled here.
  # It attaches GraphQL::Tracing::SentryTrace which wraps every field resolution
  # with a span + clock_gettime calls. On large API V2 responses (tens of
  # thousands of fields) this adds measurable request latency (cf. Skylight's
  # NotificationsTrace probe, disabled in config/application.rb for the same
  # reason). If enabling later via `config.enabled_patches << :graphql`, plan
  # for a per-field-off custom trace (only execute_multiplex/execute_query).
end
