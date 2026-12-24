# frozen_string_literal: true

describe Webhook, type: :model do
  let(:procedure) { procedures.individual }

  describe 'secret' do
    it 'is generated on create in the Standard Webhooks format' do
      webhook = procedure.webhooks.create!(url: "https://webhook.exemple.gouv.fr/hook", event_types: ["application_submitted"])

      expect(webhook.secret).to start_with(Webhook::SECRET_PREFIX)
      key = Base64.strict_decode64(webhook.secret.delete_prefix(Webhook::SECRET_PREFIX))
      expect(key.bytesize).to eq(Webhook::SECRET_BYTES)
      expect(webhook.signing_secrets).to eq([webhook.secret])
    end
  end

  describe '#renew_secret!' do
    let(:webhook) { webhooks.default }

    it 'keeps the previous secret signing during the overlap' do
      previous = webhook.secret

      webhook.renew_secret!(overlap: 2.hours)

      expect(webhook.secret).not_to eq(previous)
      expect(webhook.signing_secrets).to eq([webhook.secret, previous])

      travel 3.hours do
        expect(webhook.signing_secrets).to eq([webhook.secret])
      end
    end

    it 'revokes the previous secret at once without overlap' do
      webhook.renew_secret!(overlap: 0.hours)

      expect(webhook.previous_secret).to be_nil
      expect(webhook.signing_secrets).to eq([webhook.secret])
    end
  end

  describe 'validations' do
    subject(:webhook) { described_class.new(procedure:, url:, event_types:) }

    let(:url) { "https://webhook.exemple.gouv.fr/hook" }
    let(:event_types) { ["application_submitted"] }

    it { expect(webhook).to be_valid }

    context 'with a local url' do
      let(:url) { "http://localhost/hook" }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:url, :private_ip_url)
      end
    end

    context 'with a private ip url' do
      let(:url) { "https://192.168.1.1/hook" }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:url, :private_ip_url)
      end
    end

    context 'with a domain not allowed' do
      let(:url) { "https://hooks.editeur.com/hook" }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:url, :not_allowed)
      end
    end

    context 'with a http url' do
      let(:url) { "http://webhook.exemple.gouv.fr/hook" }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:url, :invalid)
      end
    end

    context 'with a http url saved before https was required' do
      let(:webhook) { webhooks.default.tap { it.update_column(:url, "http://webhook.exemple.gouv.fr/hook") } }

      it 'keeps it' do
        webhook.label = "Autre libellé"
        expect(webhook).to be_valid
      end
    end

    context 'with a url saved before the check' do
      let(:webhook) { webhooks.default.tap { it.update_column(:url, "https://hooks.editeur.com/hook") } }

      it 'keeps it' do
        webhook.label = "Autre libellé"
        expect(webhook).to be_valid
      end
    end

    context 'with a too long url' do
      let(:url) { "https://webhook.exemple.gouv.fr/#{'a' * Webhook::URL_MAX_LENGTH}" }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:url, :too_long)
      end
    end

    context 'with a too long label' do
      before { webhook.label = 'a' * (Webhook::LABEL_MAX_LENGTH + 1) }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:label, :too_long)
      end
    end

    context 'without event types' do
      let(:event_types) { [] }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:event_types, :blank)
      end
    end

    context 'with an unknown event type' do
      let(:event_types) { ["application_submitted", "unknown_event"] }

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:event_types, :invalid)
      end
    end

    context 'when the procedure reached the webhooks limit' do
      before do
        rows = Array.new(Webhook::MAX_PER_PROCEDURE) do |i|
          { procedure_id: procedure.id, url: "https://webhook.exemple.gouv.fr/#{i}", secret: "secret", event_types: '{application_submitted}', created_at: Time.current, updated_at: Time.current }
        end
        Webhook.insert_all(rows)
      end

      it do
        expect(webhook).not_to be_valid
        expect(webhook.errors).to be_of_kind(:base, :webhooks_limit_reached)
      end
    end
  end

  describe 'cursor initialization' do
    it 'starts after the latest event of the procedure' do
      event = WebhookEvent.create!(procedure:, dossier_id: 1, event_type: "application_submitted")
      webhook = procedure.webhooks.create!(url: "https://webhook.exemple.gouv.fr/hook", event_types: ["application_submitted"])

      expect(webhook.cursor).to eq(event.id)
    end
  end

  describe '#reactivate!' do
    let(:webhook) { webhooks.default }

    it 'resets the auto disable state and the delivery claim' do
      webhook.update!(enabled: false, auto_disabled_at: Time.current, consecutive_failures: 13, last_error: "HTTP 500", delivery_claimed_at: Time.current)

      webhook.reactivate!

      expect(webhook.enabled?).to be(true)
      expect(webhook.auto_disabled_at).to be_nil
      expect(webhook.consecutive_failures).to eq(0)
      expect(webhook.last_error).to be_nil
      expect(webhook.delivery_claimed_at).to be_nil
    end
  end

  describe '#schedule_delivery' do
    let(:webhook) { webhooks.default }

    before { webhook.debounce_delivery_flag.remove }

    it 'schedules one run per safety lag window' do
      webhook.schedule_delivery
      webhook.schedule_delivery

      expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id).once

      webhook.debounce_delivery_flag.remove
      webhook.schedule_delivery

      expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id).twice
    end

    it 'schedules anyway when Redis is unavailable' do
      allow(webhook.debounce_delivery_flag).to receive(:mark).and_return(nil)

      webhook.schedule_delivery
      webhook.schedule_delivery

      expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id).twice
    end
  end

  describe '#clear_backoff!' do
    let(:webhook) { webhooks.default }

    it 'lifts the backoff without touching the delivery claim' do
      claimed_at = Time.current.change(usec: 0)
      webhook.update!(consecutive_failures: 3, retry_at: 1.minute.from_now, last_error: "HTTP 500", delivery_claimed_at: claimed_at)

      webhook.clear_backoff!

      expect(webhook.retry_at).to be_nil
      expect(webhook.last_error).to be_nil
      expect(webhook.delivery_claimed_at).to eq(claimed_at)
    end
  end

  describe 'delivery claim invalidation' do
    let(:webhook) { webhooks.default }

    it 'clears the claim when event_types or url change, not on unrelated updates' do
      webhook.update!(delivery_claimed_at: Time.current)
      webhook.update!(label: "Autre libellé")
      expect(webhook.delivery_claimed_at).to be_present

      webhook.update!(event_types: ["message_sent"])
      expect(webhook.delivery_claimed_at).to be_nil

      webhook.update!(delivery_claimed_at: Time.current)
      webhook.update!(url: "https://webhook.exemple.gouv.fr/hook2")
      expect(webhook.delivery_claimed_at).to be_nil
    end
  end

  describe 'url change' do
    it 'forgets the backoff of the previous endpoint' do
      webhook = webhooks.default
      webhook.update!(consecutive_failures: 4, retry_at: 2.hours.from_now, last_error: "HTTP 500")

      webhook.update!(label: "Autre libellé")
      expect(webhook.retry_at).to be_present

      webhook.update!(url: "https://webhook.exemple.gouv.fr/hook2")
      expect(webhook).to have_attributes(consecutive_failures: 0, retry_at: nil, last_error: nil)
    end
  end

  describe '.subscribed_to' do
    it 'matches webhooks subscribed to the given event type' do
      expect(procedure.webhooks.subscribed_to("application_submitted")).to include(webhooks.default)
      expect(procedure.webhooks.subscribed_to("message_sent")).not_to include(webhooks.default)
    end
  end

  describe '#retry_delay' do
    let(:webhook) { webhooks.default }

    it 'follows the retry schedule, jittered' do
      webhook.consecutive_failures = 1
      expect(webhook.retry_delay).to be_within(0.5.seconds).of(5.seconds)

      webhook.consecutive_failures = 4
      expect(webhook.retry_delay).to be_within(12.minutes).of(2.hours)
    end
  end

  describe '.claimable' do
    let(:webhook) { webhooks.default }

    it 'leaves out a webhook claimed by a live run or backing off' do
      expect(Webhook.claimable.exists?(webhook.id)).to be(true)

      webhook.update!(delivery_claimed_at: 1.minute.ago)
      expect(Webhook.claimable.exists?(webhook.id)).to be(false)

      webhook.update!(delivery_claimed_at: (Webhooks::DeliveryJob::CLAIM_TTL + 1.minute).ago)
      expect(Webhook.claimable.exists?(webhook.id)).to be(true)

      webhook.update!(retry_at: 1.minute.from_now)
      expect(Webhook.claimable.exists?(webhook.id)).to be(false)

      webhook.update!(retry_at: 1.second.ago)
      expect(Webhook.claimable.exists?(webhook.id)).to be(true)
    end
  end

  describe 'event type floors' do
    it 'floors newly added types at the latest event and drops removed types' do
      webhook = procedure.webhooks.create!(url: "https://webhook.exemple.gouv.fr/hook", event_types: ["application_submitted"])
      event = WebhookEvent.create!(procedure:, dossier_id: 1, event_type: "message_sent")

      webhook.update!(event_types: ["application_submitted", "message_sent"])
      expect(webhook.event_type_floors).to eq("message_sent" => event.id)

      webhook.update!(event_types: ["application_submitted"])
      expect(webhook.event_type_floors).to eq({})
    end

    it 'filters pending events below the floor until the cursor passes it' do
      webhook = procedure.webhooks.create!(url: "https://webhook.exemple.gouv.fr/hook", event_types: ["application_submitted"])
      floored = WebhookEvent.create!(procedure:, dossier_id: 1, event_type: "message_sent")
      webhook.update!(event_types: ["application_submitted", "message_sent"])
      newer = WebhookEvent.create!(procedure:, dossier_id: 1, event_type: "message_sent")

      expect(webhook.pending_events).to eq([newer])
      expect(webhook.pending_events.to_sql).to include("NOT (")

      webhook.update!(cursor: floored.id)
      expect(webhook.pending_events).to eq([newer])
      expect(webhook.pending_events.to_sql).not_to include("NOT (")
    end
  end

  describe 'legacy event types' do
    let(:webhook) { procedure.webhooks.create!(url: "https://webhook.exemple.gouv.fr/hook", event_types: ["application_submitted"]) }

    before do
      webhook.update_columns(event_types: ["dossier_depose", "message_cree"], event_type_floors: { "message_cree" => 0 })
      webhook.reload
    end

    it 'reads the stored French names as the English ones' do
      expect(webhook.event_types).to eq(["application_submitted", "message_sent"])
      expect(webhook.event_type_floors).to eq("message_sent" => 0)
      expect(webhook).to be_valid
      expect(procedure.webhooks.subscribed_to("message_sent")).to include(webhook)
    end

    it 'matches pending events stored under either name' do
      legacy = WebhookEvent.create!(procedure:, dossier_id: 1, event_type: "dossier_depose")
      current = WebhookEvent.create!(procedure:, dossier_id: 1, event_type: "application_submitted")

      expect(WebhookEvent.where(id: legacy.id, event_type: "dossier_depose")).to exist
      expect(webhook.pending_events.order(:id)).to eq([legacy, current])
      expect(webhook.pending_events.map(&:event_type)).to eq(["application_submitted", "application_submitted"])
    end

    it 'keeps the floors when the same subscription is saved under the English names' do
      webhook.update!(event_types: ["application_submitted", "message_sent"])

      expect(webhook.event_type_floors).to eq("message_sent" => 0)
      expect(webhook.saved_change_to_event_types?).to be(false)
    end
  end
end
