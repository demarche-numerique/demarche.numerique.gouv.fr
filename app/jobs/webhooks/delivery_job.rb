# frozen_string_literal: true

module Webhooks
  class DeliveryJob < ApplicationJob
    queue_as :default

    BATCH_SIZE = 100
    # keeps a run well under CLAIM_TTL
    MAX_BATCHES_PER_RUN = 20
    TIMEOUT = 15
    MAX_RESPONSE_SIZE = 64.kilobytes
    SAFETY_LAG = 5.seconds
    CLAIM_TTL = 10.minutes

    Failure = Data.define(:error, :gone, :retry_after) do
      def initialize(error:, gone: false, retry_after: nil) = super
    end

    def perform(webhook_id)
      Sentry.set_tags(webhook: webhook_id)
      claimed_at = claim(webhook_id)
      return if claimed_at.nil?

      outcome = nil
      begin
        # read under the claim: an earlier read may hold a cursor or a
        # subscription another run or a modification has since changed
        webhook = Webhook.find_by(id: webhook_id)
        return if webhook.nil?

        Sentry.set_tags(procedure: webhook.procedure_id)
        outcome = deliver_pending_events(webhook, claimed_at)
      ensure
        release(webhook_id, claimed_at)
      end

      case outcome
      when :more
        Webhooks::DeliveryJob.perform_later(webhook_id)
      when :lagging
        webhook.schedule_delivery
      end
    end

    private

    def claim(webhook_id)
      claimed_at = Time.current
      claimed = Webhook.claimable.where(id: webhook_id).update_all(delivery_claimed_at: claimed_at) == 1
      claimed_at if claimed
    end

    def release(webhook_id, claimed_at)
      Webhook.where(id: webhook_id, delivery_claimed_at: claimed_at).update_all(delivery_claimed_at: nil)
    end

    # :more when the run stopped with events left, :lagging when the only
    # events left are inside the safety lag (their emitters may not have
    # scheduled a run, see Webhook#schedule_delivery)
    def deliver_pending_events(webhook, claimed_at)
      MAX_BATCHES_PER_RUN.times do
        ceiling = ceiling(webhook)
        events = pending_events(webhook, ceiling)

        if events.empty?
          skip_other_events(webhook, claimed_at, ceiling)
          return webhook.pending_events.exists? ? :lagging : nil
        end

        failure = deliver(webhook, events)

        if failure.nil?
          return if !advance_cursor(webhook, claimed_at, events.last.id)
        else
          register_failure(webhook, claimed_at, failure, events.last.id)
          return
        end
      end

      :more
    end

    # Only advances while this run still holds the claim: a subscription
    # change clears it (Webhook#invalidate_delivery_claim).
    def advance_cursor(webhook, claimed_at, cursor)
      advanced = Webhook
        .deliverable
        .where(id: webhook.id, delivery_claimed_at: claimed_at)
        .update_all(
          cursor:,
          consecutive_failures: 0,
          last_attempt_at: Time.current,
          last_success_at: Time.current,
          retry_at: nil,
          retry_last_event_id: nil,
          last_error: nil,
          updated_at: Time.current
        ) == 1
      webhook.reload if advanced
      advanced
    end

    # The highest id the run may deliver or move the cursor to, nil when
    # there is none. It stays below the oldest recent event, which may sit
    # next to a lower id not yet committed. Ids are not monotone in
    # created_at, hence an id horizon rather than a filter on created_at.
    # One query: an event committed between two would be passed unseen.
    def ceiling(webhook)
      events = WebhookEvent.where(procedure_id: webhook.procedure_id)
      horizon = events.where("created_at > ?", SAFETY_LAG.ago).select("MIN(id)")

      ceiling = events
        .where("id > ?", webhook.cursor)
        # no recent event: a NULL horizon, nothing to stay below
        .where("(id >= (?)) IS NOT TRUE", horizon)
        .maximum(:id)

      # A retry resends the failed batch as it was, under the same
      # webhook-id. Once its events are gone the cursor moves up to it.
      retried = webhook.retry_last_event_id
      if ceiling && retried && retried > webhook.cursor
        [ceiling, retried].min
      else
        ceiling
      end
    end

    def pending_events(webhook, ceiling)
      return [] if ceiling.nil?

      webhook.pending_events.where(id: ..ceiling).order(:id).limit(BATCH_SIZE).to_a
    end

    # Moves the cursor over other types' events so pending queries skip them.
    def skip_other_events(webhook, claimed_at, ceiling)
      return if ceiling.nil?

      Webhook
        .deliverable
        .where(id: webhook.id, delivery_claimed_at: claimed_at)
        .update_all(cursor: ceiling, updated_at: Time.current)
    end

    # nil when delivered, a Failure otherwise
    def deliver(webhook, events)
      url = PublicAddressResolver.request_url(webhook.url)
      addresses = PublicAddressResolver.addresses(url)
      # one message: telling an unresolvable host from a private one would
      # reveal internal names
      if addresses.empty? || addresses.any? { PublicAddressResolver.private_address?(it) }
        return Failure.new(error: "L'URL du webhook n'est pas autorisée")
      end

      body = payload(webhook, events)
      message_id = "msg_#{webhook.id}_#{events.first.id}_#{events.last.id}"
      timestamp = Time.current.to_i
      response = Typhoeus.post(
        url,
        body:,
        headers: {
          'Content-Type' => 'application/json',
          'webhook-id' => message_id,
          'webhook-timestamp' => timestamp.to_s,
          'webhook-signature' => signature(webhook, "#{message_id}.#{timestamp}.#{body}"),
        },
        timeout: TIMEOUT,
        maxfilesize: MAX_RESPONSE_SIZE,
        # a redirect would bypass the pinned addresses
        followlocation: false,
        resolve: PublicAddressResolver.resolve_pin(url, addresses)
      )

      if !(200..299).cover?(response.code)
        Failure.new(
          error: "HTTP #{response.code} (#{response.return_message})",
          gone: response.code == 410,
          retry_after: retry_after(response)
        )
      end
    end

    def retry_after(response)
      value = Array(response.headers&.[]('Retry-After')).first
      return if value.blank?

      delay = value.match?(/\A\d+\z/) ? value.to_i.seconds : (Time.httpdate(value) - Time.current).seconds
      [delay, Webhook::RETRY_SCHEDULE.last].min if delay.positive?
    rescue ArgumentError
      nil
    end

    def payload(webhook, events)
      {
        webhook_id: webhook.to_typed_id,
        procedure_number: webhook.procedure_id,
        events: events.map do |event|
          {
            sequence: event.id,
            type: event.event_type,
            application_number: event.dossier_id,
            timestamp: event.created_at.iso8601,
          }
        end,
      }.to_json
    end

    def signature(webhook, content)
      webhook.signing_secrets.map do |secret|
        key = Base64.strict_decode64(secret.delete_prefix(Webhook::SECRET_PREFIX))
        "v1,#{Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', key, content))}"
      end.join(' ')
    end

    # Re-read under lock: a concurrent webhookActiver may have reset the
    # counters since the run started.
    def register_failure(webhook, claimed_at, failure, last_event_id)
      webhook = Webhook.transaction do
        Webhook.deliverable.lock.find_by(id: webhook.id, delivery_claimed_at: claimed_at)&.tap do |locked|
          locked.consecutive_failures += 1
          locked.last_attempt_at = Time.current
          locked.last_error = failure.error
          locked.retry_last_event_id = last_event_id

          if failure.gone || locked.consecutive_failures >= Webhook::MAX_ATTEMPTS
            locked.enabled = false
            locked.auto_disabled_at = Time.current
          else
            locked.retry_at = [locked.retry_delay, failure.retry_after].compact.max.from_now
          end

          locked.save!
        end
      end
      return if webhook.nil?

      if webhook.enabled?
        Webhooks::DeliveryJob.set(wait_until: webhook.retry_at).perform_later(webhook.id)
      else
        notify_auto_disabled(webhook, gone: failure.gone)
      end
    end

    def notify_auto_disabled(webhook, gone:)
      webhook.procedure.administrateurs.each do |administrateur|
        AdministrateurMailer.notify_webhook_auto_disabled(administrateur, webhook, gone:).deliver_later
      end
    end
  end
end
