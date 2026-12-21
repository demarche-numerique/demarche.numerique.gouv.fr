# frozen_string_literal: true

# The Sentry performance quota is counted in spans. Most of them are queries
# and cache reads of a fraction of a millisecond, nested in requests sampled
# by the thousand: the quota used to run out two days into the month.
module SentryTraces
  MIN_SPAN_DURATION = 0.005

  # At sampling time a request is only known by its method and path: the
  # controller and action name the transaction later on.
  def self.sample_rate(sampling_context)
    parent_sampled = sampling_context[:parent_sampled]
    return parent_sampled unless parent_sampled.nil?

    env = sampling_context[:env]
    return 0.005 if env.nil?

    case [env['REQUEST_METHOD'], env['PATH_INFO']]
    in ['GET', '/ping'] then 0
    in ['POST', '/api/v2/graphql'] then 0.002
    in ['PATCH', %r{\A/dossiers/[^/]+/brouillon\z}] then 0.002
    in ['GET', _] then 0.001
    else 0.005
    end
  end

  def self.drop_short_spans(event)
    event.spans.reject! { it[:timestamp] - it[:start_timestamp] < MIN_SPAN_DURATION }
    event
  end
end
