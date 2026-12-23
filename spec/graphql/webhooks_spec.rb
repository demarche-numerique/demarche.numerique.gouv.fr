# frozen_string_literal: true

RSpec.describe Types::WebhookType, type: :graphql do
  let(:admin) { administrateurs.default }
  let(:procedure) { procedures.individual }
  let(:webhook) { webhooks.default }
  let(:context) { { administrateur_id: admin.id, procedure_ids: admin.procedure_ids, write_access: true, remote_ip: '192.168.1.23' } }
  let(:variables) { {} }
  let(:query) { '' }

  subject { API::V2::Schema.execute(query, variables:, context:) }

  let(:data) { subject['data'].deep_symbolize_keys }
  let(:errors) { subject['errors'] }

  before { Flipper.enable(:webhooks_api, procedure) }

  describe 'webhooks query' do
    let(:query) { WEBHOOKS_QUERY }
    let(:variables) { { demarcheNumber: procedure.id } }

    it 'lists the webhooks of the demarche' do
      expect(errors).to be_nil
      serialized = data[:webhooks].find { it[:id] == webhook.to_typed_id }
      expect(serialized[:url]).to eq(webhook.url)
      expect(serialized[:enabled]).to be(true)
    end

    context 'on a demarche of another administrateur' do
      let(:other_procedure) { create(:procedure, :new_administrateur) }
      let(:variables) { { demarcheNumber: other_procedure.id } }

      it { expect(errors).to be_present }
    end
  end

  describe 'webhook query' do
    let(:query) { WEBHOOK_QUERY }
    let(:variables) { { id: webhook.to_typed_id } }

    it 'returns the webhook' do
      expect(errors).to be_nil
      expect(data[:webhook][:id]).to eq(webhook.to_typed_id)
      expect(data[:webhook][:eventTypes]).to eq(webhook.event_types)
    end

    context 'with a token not authorized on the demarche' do
      let(:context) { { administrateur_id: admin.id, procedure_ids: [], write_access: true, remote_ip: '192.168.1.23' } }

      it { expect(errors).to be_present }
    end

    context 'on a discarded demarche' do
      before { procedure.discard! }

      it 'hides the webhook like the rest of the demarche' do
        expect(errors).to be_present
        expect(subject['data']).to be_nil
      end
    end
  end

  describe 'webhookCreer' do
    let(:query) { WEBHOOK_CREER_QUERY }
    let(:variables) { { demarcheNumber: procedure.id, url: "https://webhook.exemple.gouv.fr/hook", eventTypes: ["application_submitted"] } }

    it 'creates a webhook and returns the secret' do
      expect(errors).to be_nil

      payload = data[:webhookCreer]
      expect(payload[:errors]).to be_nil
      expect(payload[:secret]).to be_present
      expect(payload[:webhook][:url]).to eq("https://webhook.exemple.gouv.fr/hook")

      created = Webhook.find(ApplicationRecord.id_from_typed_id(payload[:webhook][:id]))
      expect(created.secret).to eq(payload[:secret])
      expect(created.procedure).to eq(procedure)
    end

    context 'when the feature is disabled on the demarche' do
      before { Flipper.disable(:webhooks_api, procedure) }

      it { expect(data[:webhookCreer][:errors]).to be_present }
    end

    context 'with an invalid url' do
      let(:variables) { { demarcheNumber: procedure.id, url: "http://localhost/hook", eventTypes: ["application_submitted"] } }

      it { expect(data[:webhookCreer][:errors]).to be_present }
    end

    context 'with a private ip url' do
      let(:variables) { { demarcheNumber: procedure.id, url: "https://192.168.1.1/hook", eventTypes: ["application_submitted"] } }

      it 'returns a localized validation error' do
        expect(data[:webhookCreer][:errors].sole[:message]).to include("ne doit pas pointer vers une adresse locale ou privée")
      end
    end

    context 'with a domain not allowed' do
      let(:variables) { { demarcheNumber: procedure.id, url: "https://hooks.editeur.com/hook", eventTypes: ["application_submitted"] } }

      it 'returns a localized validation error' do
        expect(data[:webhookCreer][:errors].sole[:message]).to include("doit être autorisée par notre équipe")
        expect(data[:webhookCreer][:webhook]).to be_nil
      end
    end

    context 'with a read only token' do
      let(:context) { { administrateur_id: admin.id, procedure_ids: admin.procedure_ids, write_access: false, remote_ip: '192.168.1.23' } }

      it { expect(data[:webhookCreer][:errors]).to be_present }
    end

    context 'on a demarche of another administrateur' do
      let(:other_procedure) { create(:procedure, :new_administrateur) }
      let(:variables) { { demarcheNumber: other_procedure.id, url: "https://webhook.exemple.gouv.fr/hook", eventTypes: ["application_submitted"] } }

      it { expect(data[:webhookCreer][:errors]).to be_present }
    end
  end

  describe 'webhookModifier' do
    let(:query) { WEBHOOK_MODIFIER_QUERY }
    let(:variables) { { id: webhook.to_typed_id, eventTypes: ["message_sent"] } }

    it 'updates the webhook' do
      expect(data[:webhookModifier][:errors]).to be_nil
      expect(webhook.reload.event_types).to eq(["message_sent"])
    end

    context 'on a webhook of another administrateur' do
      let(:other_webhook) { Webhook.create!(procedure: create(:procedure, :new_administrateur), url: "https://webhook.exemple.gouv.fr/hook", event_types: ["application_submitted"]) }
      let(:variables) { { id: other_webhook.to_typed_id, eventTypes: ["message_sent"] } }

      it 'hides the webhook behind a top-level error' do
        expect(errors).to be_present
        expect(data[:webhookModifier]).to be_nil
        expect(other_webhook.reload.event_types).to eq(["application_submitted"])
      end
    end

    context 'while a delivery run is in flight' do
      before { webhook.update!(delivery_claimed_at: Time.current) }

      it 'invalidates the claim and hands the backlog to a fresh delivery job' do
        expect(data[:webhookModifier][:errors]).to be_nil
        expect(webhook.reload.delivery_claimed_at).to be_nil
        expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id)
      end
    end

    context 'with an explicitly empty eventTypes' do
      let(:variables) { { id: webhook.to_typed_id, eventTypes: [] } }

      it 'returns a validation error instead of silently ignoring it' do
        expect(data[:webhookModifier][:errors]).to be_present
        expect(webhook.reload.event_types).not_to be_empty
      end
    end

    context 'with an explicitly null label' do
      let(:variables) { { id: webhook.to_typed_id, eventTypes: ["message_sent"], label: nil } }

      it 'leaves the label unchanged' do
        expect(data[:webhookModifier][:errors]).to be_nil
        expect(webhook.reload.label).to eq("Webhook de démonstration")
      end
    end
  end

  describe 'webhookSupprimer' do
    let(:query) { WEBHOOK_SUPPRIMER_QUERY }
    let(:variables) { { id: webhook.to_typed_id } }

    it 'deletes the webhook' do
      expect(data[:webhookSupprimer][:errors]).to be_nil
      expect(Webhook.exists?(webhook.id)).to be(false)
    end
  end

  describe 'webhookRenouvelerSecret' do
    let(:query) { WEBHOOK_RENOUVELER_SECRET_QUERY }
    let(:variables) { { id: webhook.to_typed_id } }

    it 'returns a new secret, the previous one signing for 24 hours by default' do
      original_secret = webhook.secret

      payload = data[:webhookRenouvelerSecret]
      expect(payload[:errors]).to be_nil
      expect(payload[:secret]).to start_with(Webhook::SECRET_PREFIX)
      expect(payload[:secret]).not_to eq(original_secret)
      expect(Time.zone.parse(payload[:webhook][:previousSecretExpiresAt])).to be_within(1.minute).of(24.hours.from_now)
      expect(webhook.reload.signing_secrets).to eq([payload[:secret], original_secret])
    end

    context 'with an explicitly null overlap' do
      let(:variables) { { id: webhook.to_typed_id, delai: nil } }

      it 'applies the default overlap' do
        expect(data[:webhookRenouvelerSecret][:errors]).to be_nil
        expect(Time.zone.parse(data[:webhookRenouvelerSecret][:webhook][:previousSecretExpiresAt])).to be_within(1.minute).of(24.hours.from_now)
      end
    end

    context 'without overlap' do
      let(:variables) { { id: webhook.to_typed_id, delai: 0 } }

      it 'revokes the previous secret at once' do
        expect(data[:webhookRenouvelerSecret][:webhook][:previousSecretExpiresAt]).to be_nil
        expect(webhook.reload.signing_secrets).to eq([webhook.secret])
      end
    end

    context 'with an overlap beyond the maximum' do
      let(:variables) { { id: webhook.to_typed_id, delai: Webhook::SECRET_OVERLAP_MAX.in_hours.to_i + 1 } }

      it 'is rejected and keeps the secret' do
        original_secret = webhook.secret

        expect(errors).to be_present
        expect(webhook.reload.secret).to eq(original_secret)
      end
    end
  end

  describe 'webhookDesactiver' do
    let(:query) { WEBHOOK_DESACTIVER_QUERY }
    let(:variables) { { id: webhook.to_typed_id } }

    it 'disables the webhook' do
      expect(data[:webhookDesactiver][:errors]).to be_nil
      expect(webhook.reload.enabled).to be(false)
    end
  end

  describe 'webhookActiver' do
    let(:query) { WEBHOOK_ACTIVER_QUERY }
    let(:variables) { { id: webhook.to_typed_id } }

    it 're-enables an auto-disabled webhook with a catch-up delivery' do
      webhook.update!(enabled: false, auto_disabled_at: Time.current, consecutive_failures: 5, last_error: "HTTP 500", delivery_claimed_at: Time.current)

      expect(data[:webhookActiver][:errors]).to be_nil

      webhook.reload
      expect(webhook.enabled).to be(true)
      expect(webhook.auto_disabled_at).to be_nil
      expect(webhook.consecutive_failures).to eq(0)
      expect(webhook.last_error).to be_nil
      expect(webhook.delivery_claimed_at).to be_nil
      expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id)
    end

    it 'only re-enqueues a delivery when already enabled, leaving the claim alone' do
      claimed_at = Time.current.change(usec: 0)
      webhook.update!(delivery_claimed_at: claimed_at)

      expect(data[:webhookActiver][:errors]).to be_nil

      expect(webhook.reload.delivery_claimed_at).to eq(claimed_at)
      expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id)
    end

    it 'lifts the backoff of an enabled webhook so the catch-up delivery is immediate' do
      webhook.update!(consecutive_failures: 5, retry_at: 1.hour.from_now, last_error: "HTTP 500")

      expect(data[:webhookActiver][:errors]).to be_nil

      webhook.reload
      expect(webhook.retry_at).to be_nil
      expect(webhook.consecutive_failures).to eq(0)
      expect(webhook.last_error).to be_nil
      expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id)
    end
  end

  describe 'webhookActiver with a url on a domain not allowed' do
    let(:query) { WEBHOOK_ACTIVER_QUERY }
    let(:variables) { { id: webhook.to_typed_id } }

    before do
      webhook.update!(enabled: false, auto_disabled_at: Time.current, last_error: "L'URL du webhook n'est pas autorisée")
      # saved before the check
      webhook.update_column(:url, "https://hooks.editeur.com/hook")
    end

    it 'keeps the webhook disabled until its url changes' do
      expect(data[:webhookActiver][:errors].sole[:message]).to include("doit être autorisée par notre équipe")
      expect(webhook.reload.enabled).to be(false)
      expect(Webhooks::DeliveryJob).not_to have_been_enqueued
    end
  end

  describe 'existing webhooks once the feature is disabled' do
    let(:variables) { { id: webhook.to_typed_id } }

    before { Flipper.disable(:webhooks_api, procedure) }

    context 'webhookDesactiver' do
      let(:query) { WEBHOOK_DESACTIVER_QUERY }

      it do
        expect(data[:webhookDesactiver][:errors]).to be_nil
        expect(webhook.reload.enabled).to be(false)
      end
    end

    context 'webhookRenouvelerSecret' do
      let(:query) { WEBHOOK_RENOUVELER_SECRET_QUERY }

      it do
        expect(data[:webhookRenouvelerSecret][:errors]).to be_nil
        expect(webhook.reload.secret).to eq(data[:webhookRenouvelerSecret][:secret])
      end
    end

    context 'webhookSupprimer' do
      let(:query) { WEBHOOK_SUPPRIMER_QUERY }

      it do
        expect(data[:webhookSupprimer][:errors]).to be_nil
        expect(Webhook.exists?(webhook.id)).to be(false)
      end
    end
  end

  WEBHOOKS_QUERY = <<-GRAPHQL
  query($demarcheNumber: Int!) {
    webhooks(demarche: { number: $demarcheNumber }) {
      id
      url
      enabled
    }
  }
  GRAPHQL

  WEBHOOK_QUERY = <<-GRAPHQL
  query($id: ID!) {
    webhook(id: $id) {
      id
      eventTypes
    }
  }
  GRAPHQL

  WEBHOOK_CREER_QUERY = <<-GRAPHQL
  mutation($demarcheNumber: Int!, $url: String!, $eventTypes: [WebhookEventTypeEnum!]!) {
    webhookCreer(input: { demarche: { number: $demarcheNumber }, url: $url, eventTypes: $eventTypes }) {
      webhook { id url }
      secret
      errors { message }
    }
  }
  GRAPHQL

  WEBHOOK_MODIFIER_QUERY = <<-GRAPHQL
  mutation($id: ID!, $eventTypes: [WebhookEventTypeEnum!], $label: String) {
    webhookModifier(input: { webhook: $id, eventTypes: $eventTypes, label: $label }) {
      webhook { id eventTypes }
      errors { message }
    }
  }
  GRAPHQL

  WEBHOOK_SUPPRIMER_QUERY = <<-GRAPHQL
  mutation($id: ID!) {
    webhookSupprimer(input: { webhook: $id }) {
      id
      errors { message }
    }
  }
  GRAPHQL

  WEBHOOK_RENOUVELER_SECRET_QUERY = <<-GRAPHQL
  mutation($id: ID!, $delai: Int) {
    webhookRenouvelerSecret(input: { webhook: $id, delaiExpirationAncienSecret: $delai }) {
      webhook { id previousSecretExpiresAt }
      secret
      errors { message }
    }
  }
  GRAPHQL

  WEBHOOK_ACTIVER_QUERY = <<-GRAPHQL
  mutation($id: ID!) {
    webhookActiver(input: { webhook: $id }) {
      webhook { id enabled }
      errors { message }
    }
  }
  GRAPHQL

  WEBHOOK_DESACTIVER_QUERY = <<-GRAPHQL
  mutation($id: ID!) {
    webhookDesactiver(input: { webhook: $id }) {
      webhook { id enabled }
      errors { message }
    }
  }
  GRAPHQL
end
