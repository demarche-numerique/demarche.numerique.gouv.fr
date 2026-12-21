# frozen_string_literal: true

# The Sentry performance quota is counted in spans. Most of them are queries
# and cache reads of a fraction of a millisecond, nested in requests sampled
# by the thousand: the quota used to run out two days into the month.
module SentryTraces
  MIN_SPAN_DURATION = 0.005

  def self.drop_short_spans(event)
    event.spans.reject! { it[:timestamp] - it[:start_timestamp] < MIN_SPAN_DURATION }
    event
  end
end
